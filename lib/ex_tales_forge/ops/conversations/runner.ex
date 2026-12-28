defmodule TalesForge.Ops.Conversations.Runner do
  @moduledoc false

  require Logger

  import Ecto.Query

  alias TalesForge.AI.LLM.Prose
  alias TalesForge.Ops.Conversations.Conversation
  alias TalesForge.Ops.Conversations.Judge
  alias TalesForge.Ops.Conversations.Prompt
  alias TalesForge.Repo

  @supervisor TalesForge.Ops.Conversations.Supervisor
  @topic "conversations"

  @spec topic() :: String.t()
  def topic, do: @topic

  @spec launch(Conversation.t()) :: {:ok, pid()} | {:error, term()}
  def launch(conversation) do
    Task.Supervisor.start_child(@supervisor, fn -> play(conversation) end)
  end

  @spec fail_interrupted() :: :ok
  def fail_interrupted do
    if Task.Supervisor.children(@supervisor) == [] do
      {count, _} =
        from(c in Conversation, where: c.status == "running")
        |> Repo.update_all(
          set: [status: "failed", stop_reason: "error", error: "interrupted", finished_at: now()]
        )

      if count > 0, do: Logger.warning("conversations interrupted count=#{count}")
    end

    :ok
  end

  defp play(conversation) do
    stop =
      try do
        loop(conversation, "a")
      rescue
        e -> {:failed, Exception.message(e)}
      catch
        kind, value -> {:failed, inspect({kind, value})}
      end

    finish(conversation.id, stop)
  end

  defp loop(conversation, side) do
    conversation = Repo.get!(Conversation, conversation.id)

    if lines_of(conversation, side) >= Conversation.lines_per_character() do
      :line_limit
    else
      speak(conversation, side)
    end
  end

  defp speak(conversation, side) do
    messages = Prompt.build(conversation, side)
    save_prompt(conversation, side, messages)
    [system, user] = Enum.map(messages, & &1["content"])

    case Prose.complete_conversation(system, user, meta: %{"conversation_id" => conversation.id}) do
      {:ok, reply} ->
        reply |> parse() |> after_reply(conversation, side)

      {:error, {:spend_cap, _kind}} ->
        :spend_cap

      {:error, reason} ->
        {:failed, inspect(reason)}
    end
  end

  defp after_reply({:ok, line, ends?}, conversation, side) do
    conversation = add_line(conversation, side, line)
    if ends?, do: :talk_ended, else: loop(conversation, other(side))
  end

  defp after_reply(:error, _conversation, _side), do: {:failed, "the reply is empty"}

  defp other("a"), do: "b"
  defp other("b"), do: "a"

  defp lines_of(conversation, side) do
    Enum.count(conversation.lines, &(&1["side"] == side))
  end

  defp parse(reply) do
    text = reply |> to_string() |> String.trim()

    case Jason.decode(strip_fences(text)) do
      {:ok, %{} = map} ->
        line = map["narrative"] || map["line"] || ""
        if String.trim(line) == "", do: :error, else: {:ok, line, map["ends_talk"] == true}

      _ when text == "" ->
        :error

      _ ->
        {:ok, text, false}
    end
  end

  defp strip_fences(text) do
    text
    |> String.replace(~r/\A```(?:json)?\s*/u, "")
    |> String.replace(~r/\s*```\z/u, "")
  end

  defp save_prompt(conversation, side, messages) do
    entry = %{
      "side" => side,
      "speaker" => conversation.setups[side]["id"],
      "messages" => messages
    }

    save(conversation.id, prompts: conversation.prompts ++ [entry])
  end

  defp add_line(conversation, side, text) do
    setup = conversation.setups[side]
    line = %{"side" => side, "speaker" => setup["id"], "name" => setup["name"], "text" => text}
    save(conversation.id, lines: conversation.lines ++ [line])
  end

  defp finish(id, stop) do
    {status, reason, error} = stop_outcome(stop)
    judge_attrs = maybe_judge(id, stop)

    save(
      id,
      Map.merge(
        %{status: status, stop_reason: reason, error: error, finished_at: now()},
        judge_attrs
      )
    )

    Logger.info("conversation done id=#{id} status=#{status} stop_reason=#{reason}")
    Phoenix.PubSub.broadcast(TalesForge.PubSub, @topic, {:conversation_updated, id})
  end

  defp stop_outcome(:talk_ended), do: {"finished", "talk_ended", nil}
  defp stop_outcome(:line_limit), do: {"finished", "line_limit", nil}
  defp stop_outcome(:spend_cap), do: {"finished", "spend_cap", nil}
  defp stop_outcome({:failed, error}), do: {"failed", "error", String.slice(error, 0, 500)}

  defp maybe_judge(id, stop) when stop in [:talk_ended, :line_limit] do
    conversation = Repo.get!(Conversation, id)

    if is_binary(conversation.round_id) and conversation.lines != [] do
      case Judge.score(conversation) do
        {:ok, score, reason} -> %{judge_score: score, judge_reason: reason}
        :error -> %{}
      end
    else
      %{}
    end
  end

  defp maybe_judge(_id, _stop), do: %{}

  defp save(id, attrs) do
    conversation = Repo.get!(Conversation, id)
    conversation |> Conversation.changeset(Map.new(attrs)) |> Repo.update!()
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second)
end
