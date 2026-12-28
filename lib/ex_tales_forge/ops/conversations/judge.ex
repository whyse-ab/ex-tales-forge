defmodule TalesForge.Ops.Conversations.Judge do
  @moduledoc false

  require Logger

  alias TalesForge.AI.LLM.Prose
  alias TalesForge.Ops.Conversations.Conversation

  @spec score(Conversation.t()) :: {:ok, integer(), String.t()} | :error
  def score(%Conversation{lines: []}), do: :error

  def score(%Conversation{} = conversation) do
    system = system_prompt()
    user = user_prompt(conversation.lines)

    case Prose.complete_conversation_judge(system, user,
           meta: %{"conversation_id" => conversation.id}
         ) do
      {:ok, reply} ->
        parse(reply)

      {:error, reason} ->
        Logger.warning(
          "conversation judge failed id=#{conversation.id} reason=#{inspect(reason)}"
        )

        :error
    end
  rescue
    e ->
      Logger.warning(
        "conversation judge crashed id=#{conversation.id} error=#{Exception.message(e)}"
      )

      :error
  end

  defp user_prompt(lines) do
    transcript = Enum.map_join(lines, "\n\n", &"#{&1["name"]}: #{&1["text"]}")
    "Conversation lines:\n#{transcript}"
  end

  defp system_prompt do
    File.read!(
      Path.join(:code.priv_dir(:ex_tales_forge), "prompts/conversation_judge_system.txt")
    )
  end

  defp parse(reply) do
    text = reply |> to_string() |> String.trim() |> strip_fences()

    with {:ok, %{"score" => score, "reason" => reason}} <- Jason.decode(text),
         true <- is_integer(score) and score in 1..5,
         true <- is_binary(reason) and String.trim(reason) != "" do
      {:ok, score, String.trim(reason)}
    else
      _ -> :error
    end
  end

  defp strip_fences(text) do
    text
    |> String.replace(~r/\A```(?:json)?\s*/u, "")
    |> String.replace(~r/\s*```\z/u, "")
  end
end
