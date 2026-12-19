defmodule TalesForge.World.Locations.RegionGridTest do
  @moduledoc """
  Issue #1062: Tin Valley region 20x20 grid, shifted child coordinates,
  leaving the village onto the region grid, one-cell region walks with
  clock advancement, grounded terrain events booked once per cell, and
  region /look output.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Game
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Talk.Read, as: TalkRead
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Pack, as: LocationPack
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions
  alias TalesForge.World.Locations.TerrainEvents
  alias TalesForge.World.Pack

  defp go(id, me, command), do: Game.slash_command(id, me, command)
  defp world(id), do: Sessions.get_session!(id).world_state

  defp terrain_events(id) do
    for r <- Chronicle.load(id),
        r.kind == "chronicle.fact" and r.payload["fact"] == "terrain_event",
        do: r.payload
  end

  describe "region grid, legend and shifted coordinates" do
    for features <- [
          ["hierarchical_locations"],
          ["inn_world", "antagonist", "hierarchical_locations"]
        ] do
      test "every child of tin_valley_region has a walkable door cell (#{inspect(features)})" do
        w = Pack.materialize("tin_valley", unquote(features))
        grid = LocationPack.grid(LocationPack.grids("tin_valley"), "tin_valley_region", 0)
        assert %Grid{scale: "region", cell_m: 200} = grid

        children = Movement.children(w, "tin_valley_region")
        assert children != []

        for child <- children do
          assert [x, y] = get_in(w, ["locations", child, "at"]), "missing at for #{child}"
          cell = Grid.at(grid, {x, y, 0})
          assert cell != nil, "#{child} at [#{x}, #{y}] is off grid"
          refute cell.blocks, "#{child} at [#{x}, #{y}] blocks walking"
        end
      end
    end

    test "shifted coordinates keep the original relative offsets" do
      w = Pack.materialize("tin_valley", ["inn_world", "hierarchical_locations"])
      locs = w["locations"]

      assert [vx, vy] = locs["tin_valley_village"]["at"]
      assert [mx, my] = locs["mine_workings"]["at"]
      assert [ox, oy] = locs["orc_approach"]["at"]
      assert [wx, wy] = locs["west_road"]["at"]

      assert [vx, vy] == [5, 10]
      assert [mx, my] == [10, 13]
      assert [ox, oy] == [15, 12]
      assert [wx, wy] == [1, 10]

      assert {mx - vx, my - vy} == {5, 3}
      assert {ox - vx, oy - vy} == {10, 2}
      assert {wx - vx, wy - vy} == {-4, 0}
    end
  end

  describe "TerrainEvents" do
    test "gives the same output for the same input and only returns kinds allowed for the terrain" do
      terrains = ["valley road", "tin hills", "pine woods", "creek", "scree"]

      for terrain <- terrains do
        allowed = TerrainEvents.allowed(terrain)
        assert allowed != []

        results =
          for x <- 0..9, y <- 0..9 do
            input = %{terrain: terrain, at: [x, y], seed: "seed-1062", time_of_day: "morning"}
            r1 = TerrainEvents.roll(input)
            r2 = TerrainEvents.roll(input)
            assert r1 == r2

            case r1 do
              :quiet ->
                :quiet

              {:event, kind} ->
                assert kind in allowed, "#{kind} not allowed on #{terrain}"
                assert is_binary(TerrainEvents.describe(kind))
                {:event, kind}
            end
          end

        quiet_count = Enum.count(results, &(&1 == :quiet))
        event_count = Enum.count(results, &match?({:event, _}, &1))
        assert quiet_count > event_count, "expected most steps quiet on #{terrain}"
        assert event_count > 0, "expected at least one event across 100 cells on #{terrain}"
      end

      assert TerrainEvents.roll(%{
               terrain: "Tin Valley village",
               at: [5, 10],
               seed: "seed-1062",
               time_of_day: "morning"
             }) == :quiet
    end

    test "a second visit to a booked cell reads the booked fact back without rolling again" do
      {:ok, session} = Sessions.create_session(%{name: "Events", adventure_id: "tin_valley"})
      id = session.id
      me = Cast.player(id)

      go(id, me, "/go out")
      go(id, me, "/go out")

      # Find a seed/cell by stepping east from [5,10] until a terrain event is booked,
      # or book one directly on [6, 10] and verify returning does not roll a second fact.
      assert %{outcome: {:ok, _}} = go(id, me, "/go east")
      assert Positions.get(world(id), session.world_state["character"]["id"]).cell == {6, 10, 0}

      # Ensure cell [6, 10] has a booked fact (if the roll was quiet, walk back and test
      # against a booked fact directly so the test is deterministic for any UUID).
      unless Enum.any?(terrain_events(id), &(&1["at"] == [6, 10])) do
        %TalesForge.Game.Schemas.SessionEvent{player_aware: false}
        |> TalesForge.Game.Schemas.SessionEvent.changeset(%{
          game_session_id: id,
          kind: "chronicle.fact",
          tick: 1,
          actor: me,
          payload: %{
            "fact" => "terrain_event",
            "place" => "tin_valley_region",
            "at" => [6, 10],
            "terrain" => "valley road",
            "kind" => "cart_tracks"
          }
        })
        |> TalesForge.Repo.insert!()
      end

      before_count = Enum.count(terrain_events(id), &(&1["at"] == [6, 10]))
      assert before_count == 1

      assert %{outcome: {:ok, _}} = go(id, me, "/go west")
      assert %{outcome: {:ok, reply}} = go(id, me, "/go east")

      after_count = Enum.count(terrain_events(id), &(&1["at"] == [6, 10]))
      assert after_count == 1
      assert reply =~ "You notice "
    end
  end

  describe "leaving the village and walking the region" do
    setup do
      {:ok, session} = Sessions.create_session(%{name: "Region", adventure_id: "tin_valley"})
      %{id: session.id, me: Cast.player(session.id), pc: session.world_state["character"]["id"]}
    end

    test "Inn -> /go out -> village -> /go out -> region at [5,10]; /go east moves one cell and advances clock; /go mine workings enters it and return works",
         %{id: id, me: me, pc: pc} do
      assert %{outcome: {:ok, _}} = go(id, me, "/go out")
      assert world(id)["location_id"] == "tin_valley_village"

      assert %{outcome: {:ok, _}} = go(id, me, "/go out")
      w = world(id)
      assert w["location_id"] == "tin_valley_region"

      assert Positions.get(w, pc) == %Position{
               grid_id: "tin_valley_region",
               cell: {5, 10, 0},
               facing: :s
             }

      clock_before = w["world_tick"]
      assert %{outcome: {:ok, walk_reply}} = go(id, me, "/go east")
      assert walk_reply =~ "valley road"

      w_after = world(id)

      assert Positions.get(w_after, pc) == %Position{
               grid_id: "tin_valley_region",
               cell: {6, 10, 0},
               facing: :e
             }

      assert w_after["world_tick"] > clock_before

      assert %{outcome: {:ok, look_reply}} = go(id, me, "/look")
      assert look_reply =~ "Underfoot: valley road."
      assert look_reply =~ "Tin Valley village"
      assert look_reply =~ "m"
      refute look_reply =~ "^^^"

      clock_before_mine = world(id)["world_tick"]
      assert %{outcome: {:ok, _}} = go(id, me, "/go mine workings")
      assert world(id)["location_id"] == "mine_workings"
      assert world(id)["world_tick"] > clock_before_mine

      assert %{outcome: {:ok, _}} = go(id, me, "/go tin valley village")
      assert world(id)["location_id"] == "tin_valley_village"
    end

    test "plain 'leave the village' from tin_valley_village resolves to tin_valley_region at [5,10]",
         %{id: id, me: me, pc: pc} do
      go(id, me, "/go out")
      assert world(id)["location_id"] == "tin_valley_village"

      rows = Chronicle.load(id)
      assert {:ok, cmd} = TalkRead.command({rows, me}, "leave the village", %{verb: "/go"})
      assert cmd.verb == :go
      assert cmd.where == "tin_valley_region"

      assert %{outcome: {:ok, _}} = go(id, me, "/go " <> cmd.where)
      assert world(id)["location_id"] == "tin_valley_region"
      assert Positions.get(world(id), pc).cell == {5, 10, 0}
    end
  end
end
