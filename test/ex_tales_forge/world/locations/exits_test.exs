defmodule TalesForge.World.Locations.ExitsTest do
  @moduledoc """
  Leaving a room with a grid: a way out goes through the
  door to the place tree's way out; a named place goes there. Includes
  Gentry's intent-eval cases h-qa05 (walk back to the inn), h-qa06 (run out
  of the inn) and h-qa09 (flee out the door) as regressions, read from
  `test/fixtures/intent_eval/items.jsonl`.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Sessions
  alias TalesForge.LocationTurns
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions

  doctest TalesForge.World.Locations.Exits

  # Out of the inn's door lands on the village street (#1059).
  @street ["tin_valley_village"]
  @door %Position{grid_id: "valley_inn", cell: {9, 0, 0}, facing: :s}

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Exits", adventure_id: "tin_valley"})
    %{id: session.id, pc: session.world_state["character"]["id"]}
  end

  test "/go out leaves the inn", %{id: id} do
    assert %{outcome: {:ok, _}} = go(id, "/go out")
    world = Sessions.get_session!(id).world_state
    assert world["location_id"] in @street
  end

  test "walking to the main door stays in the inn", %{id: id, pc: pc} do
    LocationTurns.play(id, {"I walk to the hearth", :move, "open hearth"})
    LocationTurns.play(id, {"I walk over to the main door", :move, "main door"})
    world = Sessions.get_session!(id).world_state
    assert world["location_id"] == "valley_inn"

    assert Position.neighbour(Positions.get(world, pc).cell, Positions.get(world, pc).facing) ==
             @door.cell
  end

  test "/go smithy from the inn ends at the smithy", %{id: id} do
    go(id, "/go smithy")
    assert Sessions.get_session!(id).world_state["location_id"] == "smithy"
  end

  describe "Gentry's eval cases" do
    test "h-qa09 and h-qa06: /go out of the inn leaves it for the village" do
      for item_id <- ["h-qa09", "h-qa06"] do
        {:ok, session} = Sessions.create_session(%{name: item_id, adventure_id: "tin_valley"})
        go(session.id, "/go out")
        location = Sessions.get_session!(session.id).world_state["location_id"]
        assert location == "tin_valley_village", "#{item_id}: #{location}"
      end
    end

    test "h-qa05: walk back to the inn from the square ends at the inn, on its door", %{
      id: id,
      pc: pc
    } do
      go(id, "/go out")
      assert Sessions.get_session!(id).world_state["location_id"] in @street

      go(id, "/go inn")
      world = Sessions.get_session!(id).world_state
      assert world["location_id"] == "valley_inn"
      assert Positions.get(world, pc) == @door
    end
  end

  # A move to a place is the typed command `/go <place>` (#947).
  defp go(id, command) do
    me = TalesForge.Game.Chronicle.Cast.player(id)
    TalesForge.Game.slash_command(id, me, command)
  end
end
