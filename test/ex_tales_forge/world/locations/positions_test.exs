defmodule TalesForge.World.Locations.PositionsTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Gm
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Outcome
  alias TalesForge.Game.Place
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.WorldState
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State
  alias TalesForge.World.Locations.Pack
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions

  doctest TalesForge.World.Locations.Positions.Json

  @door %Position{grid_id: "valley_inn", cell: {9, 0, 0}, facing: :s}

  describe "the world_state boundary" do
    test "positions round-trip as %Position{} structs" do
      at_bar = %Position{grid_id: "valley_inn", cell: {7, 1, 0}, facing: :w}
      {:ok, dumped} = WorldState.dump(%{"positions" => %{"pc" => at_bar}})

      assert dumped["positions"]["pc"] == %{
               "grid_id" => "valley_inn",
               "cell" => [7, 1, 0],
               "facing" => "w"
             }

      assert {:ok, %{"positions" => %{"pc" => ^at_bar}}} = WorldState.load(dumped)
    end

    test "a stored position with a missing field fails loudly" do
      assert_raise ArgumentError, ~r/bad stored position/, fn ->
        WorldState.load(%{"positions" => %{"pc" => %{"grid_id" => "valley_inn"}}})
      end
    end

    test "a position encodes as JSON" do
      assert Jason.encode!(@door) =~ ~s("cell":[9,0,0])
    end
  end

  describe "settle/3" do
    setup do: %{grids: Pack.grids("tin_valley")}

    test "a character in a place with a grid starts on the main door, facing in", %{grids: grids} do
      world = Positions.settle(%{}, grids, {"pc", "valley_inn"})
      assert Positions.get(world, "pc") == @door
    end

    test "a stored position on the place's grid is kept", %{grids: grids} do
      at_bar = %Position{@door | cell: {7, 1, 0}, facing: :w}
      world = Positions.put(%{}, "pc", at_bar)

      assert world |> Positions.settle(grids, {"pc", "valley_inn"}) |> Positions.get("pc") ==
               at_bar
    end

    test "a place with no grid drops the position", %{grids: grids} do
      world = Positions.put(%{}, "pc", @door)

      assert world |> Positions.settle(grids, {"pc", "market_square"}) |> Positions.get("pc") ==
               nil
    end
  end

  describe "authored starts" do
    setup do
      ids = TalesForge.AdventureIds
      world = TalesForge.World.Pack.materialize(ids.adventure_id(), ids.game_features())
      place = world["location_id"]
      grids = Pack.grids(world["adventure_id"])

      %{
        world: world,
        place: place,
        keeper: world["locations"][place]["keeper"],
        player: world["character"]["id"],
        other:
          Enum.find(
            ids.character_ids(ids.game_features()) |> Enum.sort(),
            &(&1 != world["locations"][place]["keeper"])
          ),
        grids: grids,
        grid: Pack.grid(grids, place, 0),
        door: TalesForge.World.Locations.Entrance.start(world, grids, place)
      }
    end

    test "the keeper starts next to the bar and faces into the place", c do
      pos = settled(c.world, c, c.keeper)

      assert %{blocks: false} = TalesForge.World.Locations.Grid.at(c.grid, pos.cell)
      assert TalesForge.Game.Chronicle.Errand.next_to_bar?(c.grid, pos.cell)

      assert %{blocks: false} =
               TalesForge.World.Locations.Grid.at(
                 c.grid,
                 Position.neighbour(pos.cell, pos.facing)
               )

      behind = opposite(pos.facing)
      bar = TalesForge.World.Locations.Grid.at(c.grid, Position.neighbour(pos.cell, behind))
      assert "bar" in [bar.item | bar.aliases]
    end

    test "an authored fixture replaces the keeper default", c do
      hearth =
        Enum.find_value(c.grid.cells, fn {_coord, cell} ->
          if "hearth" in cell.aliases, do: "hearth"
        end)

      for fixture <- [hearth, "bar desk"] do
        world = author(c, c.keeper, fixture)
        pos = settled(world, c, c.keeper)

        neighbours =
          for dir <- Position.compass(),
              cell =
                TalesForge.World.Locations.Grid.at(c.grid, Position.neighbour(pos.cell, dir)),
              cell != nil,
              do: cell

        assert Enum.any?(neighbours, &(fixture in [&1.item | &1.aliases]))
        assert %{blocks: false} = TalesForge.World.Locations.Grid.at(c.grid, pos.cell)
      end
    end

    test "an authored walkable cell places any character there", c do
      {x, y, z} = cell = Position.neighbour(c.door.cell, c.door.facing)

      for {id, value} <- [{c.keeper, [x, y]}, {c.other, [x, y, z]}, {c.player, [x, y]}] do
        assert %Position{cell: ^cell} = settled(author(c, id, value), c, id)
      end
    end

    test "a stored position stays when the character has an authored start", c do
      world = c |> author(c.keeper, "bar") |> Positions.put(c.keeper, c.door)
      assert settled(world, c, c.keeper) == c.door
    end

    test "characters without an authored start settle at the entrance", c do
      for id <- [c.player, c.other], do: assert(settled(c.world, c, id) == c.door)
    end

    test "a keeper in a place without a bar settles at the entrance", c do
      cells =
        Map.new(c.grid.cells, fn {coord, cell} ->
          if "bar" in [cell.item | cell.aliases] or cell.item == "bar desk",
            do: {coord, %{cell | item: "floor", aliases: [], blocks: false}},
            else: {coord, cell}
        end)

      grid = %{c.grid | cells: cells}
      grids = Map.put(c.grids, c.place, [grid])

      assert c.world |> Positions.settle(grids, {c.keeper, c.place}) |> Positions.get(c.keeper) ==
               TalesForge.World.Locations.Entrance.start(c.world, grids, c.place)
    end

    test "an authored start that cannot hold a character settles at the entrance", c do
      for value <- ["missing fixture", [-1, -1], [0, 0]] do
        assert settled(author(c, c.keeper, value), c, c.keeper) == c.door
      end

      world = c.world |> Positions.settle(c.grids, {c.keeper, nil})
      assert Positions.get(world, c.keeper) == nil
    end

    test "character files give each character its start in its starting place", c do
      npc =
        Map.put(
          TalesForge.AdventureIds.character(c.other, TalesForge.AdventureIds.game_features()),
          "start",
          ["1", "2"]
        )

      keeper =
        Map.put(
          TalesForge.AdventureIds.character(c.keeper, TalesForge.AdventureIds.game_features()),
          "start",
          "bar"
        )

      player = Map.put(c.world["character"], "start", [1, 2, 0])

      locations =
        TalesForge.World.Locations.Start.collect(c.world["locations"], [npc, keeper], {
          player,
          c.place
        })

      assert locations[npc["default_location_id"]]["starts"][c.other] == [1, 2]
      assert locations[keeper["default_location_id"]]["starts"][c.keeper] == "bar"
      assert locations[c.place]["starts"][c.player] == [1, 2, 0]

      bad = Map.put(npc, "start", " ")

      assert_raise ArgumentError, fn ->
        TalesForge.World.Locations.Start.collect(
          c.world["locations"],
          [Map.put(bad, "start", %{"x" => 1})],
          {%{}, c.place}
        )
      end
    end

    test "landing in a place follows the same start rules", c do
      landed =
        TalesForge.World.Locations.Entrance.land(c.world, c.grids, {c.keeper, nil, c.place})

      assert Positions.get(landed, c.keeper) == settled(c.world, c, c.keeper)
    end
  end

  defp settled(world, c, id),
    do: world |> Positions.settle(c.grids, {id, c.place}) |> Positions.get(id)

  defp author(c, id, value),
    do: put_in(c.world, ["locations", c.place, "starts"], %{id => value})

  defp opposite(:n), do: :s
  defp opposite(:s), do: :n
  defp opposite(:e), do: :w
  defp opposite(:w), do: :e

  describe "a turn" do
    test "a new session starts on the main door and the position persists across turns" do
      {:ok, session} = Sessions.create_session(%{name: "Grid", adventure_id: "tin_valley"})
      id = session.world_state["character"]["id"]

      play(session, 1)
      stored = Repo.get!(GameSession, session.id)
      assert %Position{} = pos = Positions.get(stored.world_state, id)
      assert pos == @door

      turned = Positions.put(stored.world_state, id, %Position{pos | facing: :e})
      stored |> GameSession.changeset(%{world_state: turned}) |> Repo.update!()

      assert Positions.get(Repo.get!(GameSession, session.id).world_state, id).facing == :e
      play(Repo.get!(GameSession, session.id), 2)
      assert Positions.get(Repo.get!(GameSession, session.id).world_state, id).facing == :e
    end
  end

  defp play(session, number) do
    adapters = %Effects{
      gm: fn _call -> {:ok, %GMReply{narrative: "The fire crackles."}} end,
      stream: fn _id, _chunk -> :ok end
    }

    action = %PlayerAction{
      overall_intent: "look around",
      action: %SingleAction{action_type: :observe, target: nil}
    }

    {TalesForge.Characters.Store.put_sheet(session), number}
    |> State.new({"look around", action}, role: :playtest, adapters: adapters)
    |> PremiseCheck.Step.check()
    |> Rolls.apply()
    |> Place.settle()
    |> Prompt.build()
    |> Gm.narrate()
    |> Outcome.persist()
  end
end
