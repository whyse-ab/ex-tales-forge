defmodule TalesForge.Workers.ProcessSubmit do
  @moduledoc """
  Runs one player submit of the play page in a task outside the LiveView
  process (#1053).

  The play page stores the submit and returns at once, so the
  `submit_received` acknowledgement does not wait for Jev or the narrator,
  and a reload finds the running task. The task runs the submit the way the
  page did before: a slash command (not `/ask` or `/say`) goes to the
  chronicle, other words go to `TalesForge.Game.Sessions.submit_message/3`.

  A turn or a clarification tells the page over PubSub by itself. A chronicle
  reply or a refused submit goes to the page as `{:submit_resolved, result}`.
  One running submit task per session: the task registers in
  `TalesForge.World.Registry`.

  A task, not an Oban job: the test engine of Oban runs a job inside the
  caller, which would keep the submit event waiting for the slow work.
  """

  require Logger

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @registry TalesForge.World.Registry

  @doc "Starts the task for a stored submit."
  @spec start_task(map()) :: {:ok, pid()}
  def start_task(%{session_id: session_id} = args) do
    if inline?() do
      run_registered(session_id, args)
      {:ok, self()}
    else
      Task.Supervisor.start_child(TalesForge.TaskSupervisor, fn ->
        run_registered(session_id, args)
      end)
    end
  end

  # Only the test adapter's delay makes the reply slow. Without it, tests run
  # the submit in the caller, as the old synchronous submit did, so a test
  # reads the result right after the submit. Production always uses the task.
  if Mix.env() == :test do
    defp inline?, do: Application.get_env(:ex_tales_forge, :chronicle_talk_delay_ms, 0) == 0
  else
    defp inline?, do: false
  end

  @doc "True while the submit task of the session runs."
  @spec running?(String.t()) :: boolean()
  def running?(session_id), do: Registry.lookup(@registry, {:play_submit, session_id}) != []

  # The task registers before the work starts, so a reload finds it.
  defp run_registered(session_id, args) do
    case Registry.register(@registry, {:play_submit, session_id}, nil) do
      {:ok, _owner} ->
        try do
          perform(args)
        after
          # An inline run registers the LiveView process, which lives on.
          Registry.unregister(@registry, {:play_submit, session_id})
        end

      {:error, {:already_registered, _pid}} ->
        finish(session_id, :busy)
    end
  end

  defp perform(%{session_id: session_id} = args) do
    result =
      try do
        run(session_id, args)
      rescue
        error -> crashed(session_id, Exception.message(error))
      catch
        kind, reason -> crashed(session_id, inspect({kind, reason}))
      end

    finish(session_id, result)
    :ok
  end

  defp crashed(session_id, message) do
    Logger.error("play submit crashed session=#{session_id}: #{message}")
    {:failed, :crashed}
  end

  defp run(session_id, %{slash: true, text: text}) do
    {actor, _marked, _list} = Characters.bookmarks(session_id)
    {:chronicle, text, Talk.player(session_id, actor, text)}
  end

  defp run(session_id, %{text: text} = args) do
    opts =
      for key <- [:founder, :clarification_id, :option_id], value = args[key], do: {key, value}

    case Sessions.submit_message(session_id, text, opts) do
      {:ok, %{status: :chronicle, said: said}} -> {:chronicle, String.trim(text), said}
      {:ok, _turn_or_question} -> :handed_on
      {:error, :turn_in_progress} -> :busy
      {:error, reason} -> {:failed, reason}
    end
  end

  @pending_kind "submit.pending"
  @interrupted "The Game Master did not finish your last action. Say it again."

  @doc """
  Stores one player submit of the play page as a job and returns at once (#1053),
  so the page acknowledges the submit before Jev or the narrator runs, and a
  reload finds the unfinished job. `slash` is true for a slash command that the
  chronicle plays directly. Returns `{:error, :turn_in_progress}` when a submit
  or a turn of the session is unfinished.
  """
  @spec start(String.t(), String.t(), keyword()) ::
          {:ok, {:started, pid()}} | {:error, term()}
  def start(session_id, text, opts) do
    if Sessions.turn_unfinished?(session_id) or running?(session_id) do
      {:error, :turn_in_progress}
    else
      args = %{
        session_id: session_id,
        text: String.trim(text),
        slash: opts[:slash] == true,
        founder: opts[:founder],
        clarification_id: opts[:clarification_id],
        option_id: opts[:option_id]
      }

      # The pending row comes before the job: in tests the job runs at insert.
      :started = pending_event(session_id, shown_text(session_id, args))

      {:ok, pid} = start_task(args)
      {:ok, {:started, pid}}
    end
  end

  # An option pick sends no text: it plays the words of the pending question.
  defp shown_text(session_id, %{text: "", option_id: id} = args) when is_binary(id) do
    with %GameSession{} = session <- Repo.get(GameSession, session_id),
         %{} = pending <- Sessions.pending_clarification(session.world_state) do
      String.trim(pending["player_text"] || pending["raw_action"] || "")
    else
      _none -> args.text
    end
  end

  defp shown_text(_session_id, args), do: args.text

  defp pending_event(session_id, text) do
    %SessionEvent{player_aware: false}
    |> SessionEvent.changeset(%{
      game_session_id: session_id,
      kind: @pending_kind,
      tick: 0,
      payload: %{"text" => text, "turn_number" => last_turn_number(session_id)}
    })
    |> Repo.insert!()

    :started
  end

  defp last_turn_number(session_id) do
    Repo.one(from(t in Turn, where: t.game_session_id == ^session_id, select: max(t.turn_number))) ||
      0
  end

  @doc """
  Ends a stored submit (#1053). A chronicle reply is stored in the story by
  then, so the pending row goes away. Interrupted work leaves a failure line
  in the story, so the player sees it.
  """
  @spec finish(String.t(), term()) :: :ok
  def finish(session_id, result) do
    pending = pending_row(session_id)

    cond do
      is_nil(pending) ->
        :ok

      # A turn plays on: its row stays until the turn ends.
      result == :handed_on and Sessions.turn_unfinished?(session_id) ->
        :ok

      # Another turn of the session runs: its own pending row stays.
      result == :busy ->
        Repo.delete!(pending)
        :ok

      true ->
        close_pending(pending, result)
    end

    tell_page(session_id, result)
    :ok
  end

  defp close_pending(pending, result) do
    if result == {:failed, :interrupted}, do: interrupted_event(pending)
    Repo.delete!(pending)
  end

  defp interrupted_event(pending) do
    %SessionEvent{player_aware: false}
    |> SessionEvent.changeset(%{
      game_session_id: pending.game_session_id,
      kind: Chronicle.Story.kind(),
      tick: 0,
      payload: %{
        "player_text" => pending.payload["text"],
        "engine_line" => nil,
        "prose" => @interrupted
      }
    })
    |> Repo.insert!()
  end

  # A turn or a clarification tells the page over PubSub by itself.
  defp tell_page(_session_id, :handed_on), do: :ok

  defp tell_page(session_id, result),
    do: TalesForge.Game.Sessions.PubSub.broadcast(session_id, {:submit_resolved, result})

  defp pending_row(session_id) do
    Repo.one(
      from(e in SessionEvent,
        where: e.game_session_id == ^session_id and e.kind == @pending_kind,
        order_by: [desc: fragment("seq")],
        limit: 1
      )
    )
  end

  @doc """
  The player action the session still works on (#1053): `{:running, text}`
  while its submit or turn job is unfinished, `{:interrupted, text}` when the
  work stopped without a result (then the failure line goes into the story),
  or nil.
  """
  @spec pending(String.t()) :: {:running, String.t()} | {:interrupted, String.t()} | nil
  def pending(session_id) do
    case pending_row(session_id) do
      nil ->
        nil

      row ->
        text = row.payload["text"] || ""

        cond do
          running?(session_id) or Sessions.turn_unfinished?(session_id) ->
            {:running, text}

          # The turn ended while no page was open: its result is in the story.
          last_turn_number(session_id) > (row.payload["turn_number"] || 0) ->
            Repo.delete!(row)
            nil

          true ->
            close_pending(row, {:failed, :interrupted})
            {:interrupted, text}
        end
    end
  end
end
