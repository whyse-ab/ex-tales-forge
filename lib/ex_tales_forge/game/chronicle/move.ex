defmodule TalesForge.Game.Chronicle.Move do
  @moduledoc """
  Keeps the stored places in step with the chronicle after it booked a `move`
  fact (#947, decision 0037). The chronicle `at` fact is the truth.

  The character row of the person who moved gets its latest chronicle place.
  For the player, the session's world gets it too (`"character"`,
  `"location_id"`, `"location_name"` and the people present), the world
  clock advances by the move's `ticks`, and the new place counts as
  described (`"last_scene_location"`), so the scene step asks for no second
  arrival scene. Then the world takes one step, as it did after a move
  turn: the time, travel, notice and dawdle events, one world-sim tick of
  the fronts and people, and the people who arrived.
  """

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Events
  alias TalesForge.Game.NarratedArrival
  alias TalesForge.Game.Records.Events, as: EventRows
  alias TalesForge.Game.Resolution.WorldStep
  alias TalesForge.Game.Rules.Mechanics
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo
  alias TalesForge.World

  @doc """
  Follows a booked `move` fact of `session_id`. `rows` is the chronicle after
  the append, and `new_rows` are the rows the chronicle just appended. Rows
  that are no move change nothing.
  """
  @spec follow(Ecto.UUID.t(), [map()], [map()]) :: :ok
  def follow(session_id, rows, new_rows) do
    case Enum.find(new_rows, &match?(%{payload: %{"fact" => "move"}}, &1)) do
      nil -> :ok
      move -> follow_move(session_id, rows, move.payload)
    end
  end

  defp follow_move(session_id, rows, move) do
    places = Map.new(Facts.people(rows), &{&1, Facts.place(rows, &1)})
    player = player(session_id)
    store_place(session_id, move["who"], places[move["who"]])

    session = Repo.get!(GameSession, session_id) |> Characters.put_sheets()
    world = session.world_state || %{}
    moved = player_world(world, session_id, {places[player] || world["location_id"], move})

    session |> GameSession.changeset(%{world_state: moved}) |> Repo.update!()
    if move["who"] == player, do: world_step(session, world, moved)
    :ok
  end

  # Only the person who moved: the other people move by the world tick,
  # which the chronicle does not record.
  defp player(session_id) do
    Repo.one(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id and c.controller in ~w(player bot),
        order_by: [asc: c.slug],
        limit: 1,
        select: c.id
    )
  end

  defp store_place(_session_id, _who, place) when not is_binary(place), do: :ok

  defp store_place(session_id, who, place) do
    Repo.update_all(
      from(c in GameCharacter,
        where: c.game_session_id == ^session_id and c.id == ^who and c.location_id != ^place
      ),
      set: [location_id: place]
    )

    :ok
  end

  defp player_world(world, session_id, {here, move}) do
    world
    |> Map.put("location_id", here)
    |> Map.put("location_name", Movement.name(world, here))
    |> Map.put("present_npcs", Characters.sync_present(session_id, here))
    |> put_player_place(here)
    |> World.advance_clock(move["ticks"] || 1)
    |> NarratedArrival.mark(world)
    |> settle_positions(session_id, move)
  end

  @doc """
  The session's world_state (with `actor`'s position settled on `here` when
  `here` has a grid) and the key `actor` uses in `world_state["positions"]`.
  """
  @spec world_for(Ecto.UUID.t(), String.t(), String.t() | nil) :: {map(), String.t()} | nil
  def world_for(session_id, actor, here) do
    case Repo.get(GameSession, session_id) do
      nil ->
        nil

      session ->
        session = Characters.put_sheets(session)
        world = session.world_state || %{}
        key = position_key(session_id, world, actor)
        {settle_one(world, key, here), key}
    end
  end

  @doc ~s(Persists `pos` for `actor` in the session's `world_state["positions"]`.)
  @spec save_position(Ecto.UUID.t(), String.t(), struct()) :: :ok
  def save_position(session_id, actor, pos) do
    session = Repo.get!(GameSession, session_id) |> Characters.put_sheets()
    world = session.world_state || %{}
    key = position_key(session_id, world, actor)
    updated = World.put_position(world, key, pos)
    session |> GameSession.changeset(%{world_state: updated}) |> Repo.update!()
    :ok
  end

  defp settle_one(world, key, here) when is_binary(here) do
    case Map.get(world, "adventure_id") do
      adv when is_binary(adv) -> World.settle_position(world, World.grids(adv), {key, here})
      _none -> world
    end
  end

  defp settle_one(world, _key, _here), do: world

  defp position_key(session_id, world, actor) do
    if actor == player(session_id) do
      get_in(world, ["character", "id"]) || actor
    else
      case Ecto.UUID.cast(actor) do
        {:ok, _uuid} ->
          Repo.one(
            from c in GameCharacter,
              where: c.game_session_id == ^session_id and c.id == ^actor,
              select: c.slug
          ) || actor

        :error ->
          actor
      end
    end
  end

  defp put_player_place(%{"character" => %{} = sheet} = world, here),
    do: %{world | "character" => Map.put(sheet, "location_id", here)}

  defp put_player_place(world, _here), do: world

  # Each person stands on the main door (or child door / first walkable cell)
  # of its place when its grid position is from another place. When the person
  # who moved left a child for its parent, it lands on the child's `at` cell.
  defp settle_positions(world, session_id, move) do
    grids = World.grids(Map.get(world, "adventure_id") || "crossroads_ledger")
    pc = get_in(world, ["character", "id"])
    player = player(session_id)

    placed =
      for c <- Repo.all(from c in GameCharacter, where: c.game_session_id == ^session_id),
          is_binary(c.location_id) do
        key = if(c.id == player, do: pc || c.id, else: c.slug || c.id)
        {c.id, key, c.location_id}
      end

    Enum.reduce(placed, world, fn {cid, key, loc}, acc ->
      if cid == move["who"] do
        World.land_position(acc, grids, {key, move["from"], loc})
      else
        World.settle_position(acc, grids, {key, loc})
      end
    end)
  end

  # The world step of a move, as a move turn did it: the turn's own events
  # and world-sim tick (`WorldStep.simulate/2`), with no action and no
  # roll, so the move is a plain move and an enter notice is
  # `player.failed_notice`. The place before is the session's place: the
  # character row already has the new place.
  defp world_step(session, before, after_move) do
    {events, sim} =
      WorldStep.simulate(
        %Events.Turn{
          player_action: nil,
          handler: nil,
          mechanical: nil,
          world_before: Map.delete(before, "character"),
          world_after: after_move
        },
        session.id
      )

    world = after_move |> WorldStep.perceived(events, sim) |> Mechanics.apply_vitality(nil)

    {:ok, _} =
      Ecto.Multi.new()
      |> Ecto.Multi.update(:session, GameSession.changeset(session, %{world_state: world}))
      |> EventRows.multi_insert(%{"game_session_id" => session.id}, events)
      |> World.persist_fronts(session.id, sim)
      |> Characters.persist_turn(%{session_id: session.id, sim: sim, events: events})
      |> Repo.transaction()

    :ok
  end
end
