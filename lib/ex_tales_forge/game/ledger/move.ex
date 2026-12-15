defmodule TalesForge.Game.Ledger.Move do
  @moduledoc """
  Keeps the stored places in step with the ledger after it booked a `move`
  fact (#947, decision 0037). The ledger `at` fact is the truth.

  The character row of the person who moved gets its latest ledger place.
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
  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.NarratedArrival
  alias TalesForge.Game.Rules.Arrivals
  alias TalesForge.Game.Rules.Mechanics
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo
  alias TalesForge.World
  alias TalesForge.World.Perception

  @doc """
  Follows a booked `move` fact of `session_id`. `rows` is the ledger after
  the append, and `new_rows` are the rows the ledger just appended. Rows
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
  # which the ledger does not record.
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
    |> settle_positions(session_id)
  end

  defp put_player_place(%{"character" => %{} = sheet} = world, here),
    do: %{world | "character" => Map.put(sheet, "location_id", here)}

  defp put_player_place(world, _here), do: world

  # Each person stands on the main door of its place, facing in, when its
  # grid position is from another place, as `TalesForge.Game.Place.settle/1`
  # puts it on a turn.
  defp settle_positions(world, session_id) do
    grids = World.grids(Map.get(world, "adventure_id") || "crossroads_ledger")
    pc = get_in(world, ["character", "id"])
    player = player(session_id)

    placed =
      for c <- Repo.all(from c in GameCharacter, where: c.game_session_id == ^session_id),
          is_binary(c.location_id) do
        {if(c.id == player, do: pc || c.id, else: c.slug || c.id), c.location_id}
      end

    Enum.reduce(placed, world, &World.settle_position(&2, grids, &1))
  end

  # The world step of a move, as a move turn did it.
  defp world_step(session, before, after_move) do
    fronts = World.sim_fronts(session.id)
    people = Characters.sim_people(session.id)
    events = move_events(fronts ++ people, before, after_move)

    {:ok, sim} = World.tick(%{fronts: fronts, people: people, events: events})
    {ticked, ticked_sim} = Arrivals.after_tick({events, sim}, people, after_move)
    world = perceived(after_move, ticked, ticked_sim)

    {:ok, _} =
      Ecto.Multi.new()
      |> Ecto.Multi.update(:session, GameSession.changeset(session, %{world_state: world}))
      |> insert_events(session.id, ticked)
      |> World.persist_fronts(session.id, ticked_sim)
      |> Characters.persist_turn(%{session_id: session.id, sim: ticked_sim, events: ticked})
      |> Repo.transaction()

    :ok
  end

  defp perceived(world, events, sim) do
    hidden = Enum.reject(events, & &1["player_aware"])

    world
    |> Arrivals.present(sim.people)
    |> Perception.scrub_situation_lines(hidden)
    |> Perception.snapshot_public_facts(sim.fronts ++ sim.people)
    |> Arrivals.put(sim)
    |> Mechanics.apply_vitality(nil)
  end

  defp insert_events(multi, session_id, events) do
    events
    |> Enum.with_index()
    |> Enum.reduce(multi, fn {event, index}, multi ->
      Ecto.Multi.insert(
        multi,
        {:event, index},
        SessionEvent.changeset(%SessionEvent{}, Map.put(event, "game_session_id", session_id))
      )
    end)
  end

  # The events of the move: time passed, the travel, the enter notice of the
  # place reached, and the dawdling in town.
  defp move_events(actors, before, after_move) do
    from = before["location_id"]
    to = after_move["location_id"]
    tick = after_move["world_tick"]
    delta = tick - before["world_tick"]
    at = %{tick: tick, to: to}

    [event(Map.merge(at, %{kind: "time.passed", actor: "world"}), %{"delta_ticks" => delta})] ++
      travel(at, from) ++ notice(actors, at, from) ++ dawdle(actors, at, delta)
  end

  defp travel(%{to: to} = at, from) when is_binary(from) and from != to,
    do: [
      event(Map.merge(at, %{kind: "player.travel", actor: "player"}), %{
        "from" => from,
        "to" => to
      })
    ]

  defp travel(_at, _from), do: []

  # The enter triggers of the fronts and people at the place reached. `/go`
  # has no roll, so the move is a plain move.
  defp notice(actors, %{to: to} = at, from) when from != to do
    for {trigger, _actor} <- triggers(actors, "enter"),
        trigger["location_id"] == to do
      event(
        Map.merge(at, %{kind: trigger["event"] || "player.failed_notice", actor: "player"}),
        %{}
      )
      |> Map.put("player_aware", false)
    end
  end

  defp notice(_actors, _at, _from), do: []

  # The time that passed in town counts as dawdling, as after a turn.
  defp dawdle(actors, %{to: to} = at, delta) do
    for {trigger, _actor} <- triggers(actors, "time.passed"),
        to in List.wrap(trigger["player_in"]) do
      event(Map.merge(at, %{kind: "player.dawdled", actor: "player"}), %{"delta_ticks" => delta})
    end
    |> Enum.uniq()
  end

  defp triggers(actors, on) do
    for actor <- actors,
        trigger <- List.wrap(actor_triggers(actor)),
        trigger["on"] == on,
        do: {trigger, actor}
  end

  defp actor_triggers(%{definition: defn}), do: defn["triggers"]
  defp actor_triggers(%{"definition" => defn}), do: defn["triggers"]
  defp actor_triggers(_actor), do: []

  defp event(%{tick: tick, to: to, kind: kind, actor: actor}, payload) do
    %{
      "kind" => kind,
      "actor" => actor,
      "player_aware" => true,
      "tick" => tick,
      "location_id" => to,
      "payload" => payload
    }
  end
end
