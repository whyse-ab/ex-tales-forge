defmodule TalesForge.World.Locations.VillageGridTest do
  @moduledoc """
  Issue #1059: Tin Valley village 20x20 grid, leaving and entering through
  the parent, walking by direction or spot on the village grid, grid-aware
  /look, and position persistence across reload.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Game
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Pack, as: LocationPack
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions
  alias TalesForge.World.Pack

  defp go(id, me, command), do: Game.slash_command(id, me, command)
  defp world(id), do: Sessions.get_session!(id).world_state
  defp moves(id), do: for(r <- Chronicle.load(id), r.payload["fact"] == "move", do: r.payload)
  defp chronicle_tick(id), do: Facts.tick(Chronicle.load(id))

  describe "village grid and child doors" do
    for features <- [
          ["hierarchical_locations"],
          ["inn_world", "antagonist", "hierarchical_locations"]
        ] do
      test "every child of tin_valley_village has its at cell on a walkable cell (#{inspect(features)})" do
        w = Pack.materialize("tin_valley", unquote(features))
        grid = LocationPack.grid(LocationPack.grids("tin_valley"), "tin_valley_village", 0)
        assert %Grid{scale: "settlement", cell_m: 20} = grid

        children = Movement.children(w, "tin_valley_village")
        assert children != []

        for child <- children do
          assert [x, y] = get_in(w, ["locations", child, "at"]), "missing at for #{child}"
          cell = Grid.at(grid, {x, y, 0})
          assert cell != nil, "#{child} at [#{x}, #{y}] is off grid"
          refute cell.blocks, "#{child} at [#{x}, #{y}] blocks walking"
        end
      end
    end
  end

  describe "leaving and entering through the parent" do
    setup do
      {:ok, session} = Sessions.create_session(%{name: "Village", adventure_id: "tin_valley"})
      %{id: session.id, me: Cast.player(session.id), pc: session.world_state["character"]["id"]}
    end

    test "/go out from valley_inn lands in tin_valley_village at [2, 3] facing south", %{
      id: id,
      me: me,
      pc: pc
    } do
      assert %{outcome: {:ok, _}} = go(id, me, "/go out")
      w = world(id)
      assert w["location_id"] == "tin_valley_village"

      assert Positions.get(w, pc) == %Position{
               grid_id: "tin_valley_village",
               cell: {2, 3, 0},
               facing: :s
             }
    end

    for {place_cmd, expected_cell, expected_facing} <- [
          {"/go inn yard", {1, 3, 0}, :s},
          {"/go smithy", {6, 4, 0}, :s},
          {"/go maude's cottage", {5, 6, 0}, :e}
        ] do
      test "/go out after #{place_cmd} lands on its own at cell", %{id: id, me: me, pc: pc} do
        assert %{outcome: {:ok, _}} = go(id, me, unquote(place_cmd))
        assert %{outcome: {:ok, _}} = go(id, me, "/go out")
        w = world(id)
        assert w["location_id"] == "tin_valley_village"

        assert Positions.get(w, pc) == %Position{
                 grid_id: "tin_valley_village",
                 cell: unquote(Macro.escape(expected_cell)),
                 facing: unquote(expected_facing)
               }
      end
    end

    test "arriving in tin_valley_village from tin_valley_region lands on the Valley Inn door", %{
      id: id,
      me: me,
      pc: pc
    } do
      assert %{outcome: {:ok, _}} = go(id, me, "/go tin valley")
      assert world(id)["location_id"] == "tin_valley_region"

      assert Positions.get(world(id), pc) == %Position{
               grid_id: "tin_valley_region",
               cell: {5, 10, 0},
               facing: :s
             }

      assert %{outcome: {:ok, _}} = go(id, me, "/go tin valley village")
      w = world(id)
      assert w["location_id"] == "tin_valley_village"

      assert Positions.get(w, pc) == %Position{
               grid_id: "tin_valley_village",
               cell: {2, 3, 0},
               facing: :s
             }
    end

    test "/go valley inn and /go market square from the village enter those places", %{
      id: id,
      me: me,
      pc: pc
    } do
      go(id, me, "/go out")
      assert world(id)["location_id"] == "tin_valley_village"

      assert %{outcome: {:ok, _}} = go(id, me, "/go valley inn")
      w = world(id)
      assert w["location_id"] == "valley_inn"
      assert Positions.get(w, pc) == %Position{grid_id: "valley_inn", cell: {9, 0, 0}, facing: :s}

      go(id, me, "/go out")
      assert %{outcome: {:ok, _}} = go(id, me, "/go market square")
      w = world(id)
      assert w["location_id"] == "market_square"
      assert Positions.get(w, pc) == nil
    end
  end

  describe "walking on the village grid" do
    setup do
      {:ok, session} = Sessions.create_session(%{name: "Walk", adventure_id: "tin_valley"})
      me = Cast.player(session.id)
      pc = session.world_state["character"]["id"]
      go(session.id, me, "/go out")
      %{id: session.id, me: me, pc: pc}
    end

    test "direction walk moves along the street, books no move fact, and costs no tick", %{
      id: id,
      me: me,
      pc: pc
    } do
      moves_before = length(moves(id))
      tick_before = chronicle_tick(id)
      clock_before = world(id)["world_tick"]

      assert %{outcome: {:ok, reply}, facts: []} = go(id, me, "/go south")
      assert reply =~ "muddy street"

      w = world(id)
      assert w["location_id"] == "tin_valley_village"

      assert Positions.get(w, pc) == %Position{
               grid_id: "tin_valley_village",
               cell: {2, 4, 0},
               facing: :s
             }

      assert length(moves(id)) == moves_before
      assert chronicle_tick(id) == tick_before
      assert w["world_tick"] == clock_before
    end

    test "blocked first step is refused and moves nothing", %{id: id, me: me, pc: pc} do
      before_pos = Positions.get(world(id), pc)
      moves_before = length(moves(id))
      tick_before = chronicle_tick(id)

      assert %{outcome: {:refused, reason}} = go(id, me, "/go north")
      assert reason =~ "the way north is blocked by house"
      assert Positions.get(world(id), pc) == before_pos
      assert length(moves(id)) == moves_before
      assert chronicle_tick(id) == tick_before
    end

    test "direction walk stops on a child door without entering the child", %{
      id: id,
      me: me,
      pc: pc
    } do
      assert %{outcome: {:ok, reply}, facts: []} = go(id, me, "/go w")
      assert reply =~ "Inn yard door"
      assert world(id)["location_id"] == "tin_valley_village"

      assert Positions.get(world(id), pc) == %Position{
               grid_id: "tin_valley_village",
               cell: {1, 3, 0},
               facing: :w
             }

      go(id, me, "/go e")
      go(id, me, "/go s")
      assert %{outcome: {:ok, reply2}, facts: []} = go(id, me, "/go e")
      assert reply2 =~ "Market Square door"
      assert world(id)["location_id"] == "tin_valley_village"

      assert Positions.get(world(id), pc) == %Position{
               grid_id: "tin_valley_village",
               cell: {4, 4, 0},
               facing: :e
             }
    end

    test "spot walk to a child door or legend item updates position only", %{
      id: id,
      me: me,
      pc: pc
    } do
      moves_before = length(moves(id))
      tick_before = chronicle_tick(id)

      assert %{outcome: {:ok, reply}, facts: []} = go(id, me, "/go market square door")
      assert reply =~ "Market Square door"
      assert world(id)["location_id"] == "tin_valley_village"
      assert Positions.get(world(id), pc).cell == {4, 4, 0}

      assert %{outcome: {:ok, reply2}, facts: []} = go(id, me, "/go ore cart")
      assert reply2 =~ "ore cart"
      assert world(id)["location_id"] == "tin_valley_village"
      assert length(moves(id)) == moves_before
      assert chronicle_tick(id) == tick_before
    end

    test "GridWalk.walk_to_doors walks directly onto a child door named by child name" do
      grid = LocationPack.grid(LocationPack.grids("tin_valley"), "tin_valley_village", 0)
      start = %Position{grid_id: "tin_valley_village", cell: {2, 3, 0}, facing: :s}

      doors = %{
        {4, 4, 0} => %{
          id: "market_square",
          name: "Market Square",
          terms: ["market square", "square"]
        }
      }

      assert {:moved, %Position{cell: {4, 4, 0}}} =
               TalesForge.World.Locations.GridWalk.walk_to_doors(
                 {grid, start},
                 "market square",
                 doors
               )
    end

    test "position survives reload from Postgres", %{id: id, me: me, pc: pc} do
      assert %{outcome: {:ok, _}} = go(id, me, "/go south")

      reloaded = Repo.get!(GameSession, id)

      assert Positions.get(reloaded.world_state, pc) ==
               %Position{grid_id: "tin_valley_village", cell: {2, 4, 0}, facing: :s}
    end
  end

  describe "grid-aware /look" do
    setup do
      {:ok, session} = Sessions.create_session(%{name: "Look", adventure_id: "tin_valley"})
      %{id: session.id, me: Cast.player(session.id)}
    end

    test "/look in the Inn still shows the Inn glance", %{id: id, me: me} do
      assert %{outcome: {:ok, reply}} = go(id, me, "/look")
      assert reply =~ "A smoky common room with low beams"
      assert reply =~ "a worn bar lined with mugs"
    end

    test "/look on the village shows the Around you line with child names and distances, and no raw ASCII",
         %{id: id, me: me} do
      go(id, me, "/go out")
      assert %{outcome: {:ok, reply}} = go(id, me, "/look")

      assert reply =~ "Around you:"
      assert reply =~ "Valley Inn door behind you, 0 m"
      assert reply =~ "Market Square to the east, 44.5 m"
      assert reply =~ "Inn yard to the west, 20 m"
      assert reply =~ "ore cart to the south, 40 m"
      refute reply =~ "####"
      refute reply =~ ",,,,"
    end

    test "/look in a place without a grid has no Around you line", %{id: id, me: me} do
      go(id, me, "/go market square")
      assert %{outcome: {:ok, reply}} = go(id, me, "/look")
      refute reply =~ "Around you:"
    end
  end
end
