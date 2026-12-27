defmodule TalesForge.Game.Chronicle.GridAsk do
  @moduledoc """
  Answers `/go` and `/look` of a session with the session's stored grid
  positions (#1059, #1062). A grid walk (`/go` direction or spot) saves the
  new position, advances the clock at region scale, and reads or books any
  grounded terrain event. `/look` adds the "Around you" line. Other results
  are booked as `TalesForge.Game.Chronicle.ask/3` books them.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.GridPositions
  alias TalesForge.Game.Chronicle.GridWalk
  alias TalesForge.Game.Chronicle.Move
  alias TalesForge.Game.Chronicle.TerrainEvents
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo

  @doc "Answers `{kind, command}` (`kind` is `:command` or `:resolve`) on `rows`."
  @spec ask(Ecto.UUID.t(), [map()], {:command | :resolve, Command.t()}) :: {term(), [map()]}
  def ask(session_id, rows, {kind, %Command{} = command}) do
    opts = world_opts(session_id, rows, command.actor)

    case check(rows, command, opts) do
      {:walk, pos, reply, meta} ->
        TerrainEvents.after_walk(
          {session_id, rows, kind, command.actor},
          {pos, reply, meta},
          opts
        )

      result ->
        {reply, new} = Commands.booked(rows, command, result)
        rows = append(session_id, rows, new)
        Move.follow(session_id, rows, new)
        {if(kind == :resolve, do: {reply, new}, else: reply), rows}
    end
  end

  defp check(rows, %Command{verb: :look, actor: actor}, opts) do
    {:ok, [], text} = Commands.Look.run(rows, actor, nil)
    {:ok, [], text <> GridWalk.around(rows, actor, opts)}
  end

  defp check(rows, %Command{verb: :go} = command, opts),
    do: GridWalk.with_opts(opts, fn -> Commands.Go.Free.run(rows, command.actor, command) end)

  defp world_opts(session_id, rows, actor) do
    case GridPositions.world_for(session_id, actor, Facts.place(rows, actor)) do
      {world, pos_key} -> [world: world, pos_key: pos_key]
      nil -> []
    end
  end

  # Inserts new rows and returns the chronicle with them, as the chronicle does.
  defp append(session_id, rows, new) do
    Enum.each(new, fn row ->
      %SessionEvent{player_aware: false}
      |> SessionEvent.changeset(Map.put(row, :game_session_id, session_id))
      |> Repo.insert!()
    end)

    rows ++ new
  end
end
