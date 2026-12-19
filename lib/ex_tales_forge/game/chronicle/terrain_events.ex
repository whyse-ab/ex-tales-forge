defmodule TalesForge.Game.Chronicle.TerrainEvents do
  @moduledoc """
  Books and reads grounded region terrain events as chronicle facts (#1062).

  When a character steps onto a region cell, reads any booked `terrain_event`
  fact for `[x, y]`. When none exists, rolls `TalesForge.World.roll_terrain_event/1`
  and books one chronicle fact if an event fires. On return visits the booked
  fact is read back without rolling again.
  """

  import Ecto.Query

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.GridPositions
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo
  alias TalesForge.World

  @doc "The booked terrain event kind at `coord` of `place` on `rows`, or nil."
  @spec booked([Facts.row()], String.t(), [integer()]) :: String.t() | nil
  def booked(rows, place, [x, y]) do
    Enum.find_value(rows, fn
      %{
        kind: "chronicle.fact",
        payload: %{
          "fact" => "terrain_event",
          "place" => ^place,
          "at" => [^x, ^y],
          "kind" => kind
        }
      } ->
        kind

      _other ->
        nil
    end)
  end

  @doc """
  Reads or books a grounded terrain event after a grid walk. Non-region walks
  change nothing.
  """
  @spec on_walk({Ecto.UUID.t(), [map()], String.t()}, {struct(), String.t(), map()}, keyword()) ::
          {String.t(), [map()], [map()]}
  def on_walk({session_id, rows, actor}, {pos, reply, %{scale: "region"} = meta}, opts) do
    {x, y, _z} = pos.cell

    case booked(rows, pos.grid_id, [x, y]) do
      kind when is_binary(kind) ->
        {with_event(reply, kind), rows, []}

      nil ->
        roll_and_book({session_id, rows, actor}, {pos.grid_id, [x, y], meta.terrain, reply}, opts)
    end
  end

  def on_walk({_session_id, rows, _actor}, {_pos, reply, _meta}, _opts), do: {reply, rows, []}

  @doc "Metadata for a grid walk: scale, clock ticks, and destination terrain."
  @spec walk_meta(map(), map(), {map(), String.t()}) :: map()
  def walk_meta(grid, from, {to, terrain}),
    do: %{scale: grid.scale, ticks: walk_ticks(grid, from, to), terrain: terrain}

  defp walk_ticks(%{scale: "region", cell_m: cell_m}, %{cell: {x1, y1, _}}, %{cell: {x2, y2, _}}) do
    steps = abs(x2 - x1) + abs(y2 - y1)
    if steps > 0, do: max(1, round(steps * cell_m / 1200)), else: 0
  end

  defp walk_ticks(_grid, _from, _to), do: 0

  @doc "Persists a grid walk position, advances clock at region scale, and books any terrain event."
  @spec after_walk(
          {Ecto.UUID.t(), [map()], atom(), String.t()},
          {struct(), String.t(), map()},
          keyword()
        ) ::
          {term(), [map()]}
  def after_walk({session_id, rows, kind, actor}, {pos, reply, meta}, opts) do
    GridPositions.save_walk(session_id, actor, {pos, meta.ticks})
    {reply, rows, new} = on_walk({session_id, rows, actor}, {pos, reply, meta}, opts)
    outcome = {:ok, reply}
    {if(kind == :resolve, do: {outcome, new}, else: outcome), rows}
  end

  @doc "World surroundings with any booked region terrain event appended."
  @spec surroundings(Ecto.UUID.t(), map()) :: String.t() | nil
  def surroundings(session_id, world) do
    case World.surroundings(world) do
      nil ->
        nil

      text ->
        case prompt_line(session_id, world) do
          nil -> text
          line -> text <> "\n" <> line
        end
    end
  end

  @doc "The booked terrain event line for the GM prompt at the PC's region cell, or nil."
  @spec prompt_line(Ecto.UUID.t(), map()) :: String.t() | nil
  def prompt_line(session_id, world) do
    with {place, coord} <- region_cell(world),
         kind when is_binary(kind) <- booked_in_db(session_id, place, coord),
         text when is_binary(text) <- World.terrain_event_text(kind) do
      "event: " <> text
    else
      _none -> nil
    end
  end

  defp region_cell(world) do
    with pc when is_binary(pc) <- get_in(world, ["character", "id"]),
         {%{scale: "region", id: place}, %{cell: {x, y, _z}}} <- World.grid_position(world, pc) do
      {place, [x, y]}
    else
      _none -> nil
    end
  end

  defp booked_in_db(session_id, place, [x, y]) do
    Repo.all(
      from e in SessionEvent,
        where: e.game_session_id == ^session_id and e.kind == "chronicle.fact",
        order_by: [asc: e.id],
        select: %{kind: e.kind, payload: e.payload}
    )
    |> booked(place, [x, y])
  end

  defp roll_and_book({session_id, rows, actor}, {place, coord, terrain, reply}, opts) do
    period = World.clock_period(get_in(opts, [:world, "world_tick"]) || 36)

    case World.roll_terrain_event(%{
           terrain: terrain,
           at: coord,
           seed: session_id,
           time_of_day: period
         }) do
      :quiet ->
        {reply, rows, []}

      {:event, kind} ->
        kind_str = Atom.to_string(kind)
        row = event_row(rows, actor, {place, coord, terrain, kind_str})
        insert_row!(session_id, row)
        {with_event(reply, kind_str), rows ++ [row], [row]}
    end
  end

  defp event_row(rows, actor, {place, coord, terrain, kind_str}) do
    %{
      kind: "chronicle.fact",
      tick: Facts.tick(rows),
      actor: actor,
      payload: %{
        "fact" => "terrain_event",
        "place" => place,
        "at" => coord,
        "terrain" => terrain,
        "kind" => kind_str
      }
    }
  end

  defp insert_row!(session_id, row) do
    %SessionEvent{player_aware: false}
    |> SessionEvent.changeset(Map.put(row, :game_session_id, session_id))
    |> Repo.insert!()
  end

  defp with_event(reply, kind) do
    case World.terrain_event_text(kind) do
      text when is_binary(text) -> reply <> " You notice " <> text <> "."
      nil -> reply
    end
  end
end
