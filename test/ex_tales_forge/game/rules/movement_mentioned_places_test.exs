defmodule TalesForge.Game.Rules.MovementMentionedPlacesTest do
  @moduledoc """
  Characterization of `Movement.mentioned_places/3` before round 2 PR 3.
  The turn cases play the text through the public turn path with no LLM
  calls (`Intent.heuristic_intent/2`, `Intent.validate_player_action/2`,
  `State.new/3`, `PremiseCheck.Step.check/1`, `Game.Rolls.apply/1`) from the
  Valley Inn in tin_valley.
  """
  use TalesForge.DataCase, async: true

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Context
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State

  @square Ids.place_id_called("the square")
  @west_road Ids.place_id_called("west road")

  defp play(session, text) do
    context = Context.build_intent_context(session)
    extraction = Intent.heuristic_intent(text, context)
    action = Intent.validate_player_action(extraction, context)

    turn =
      {session, 1}
      |> State.new({text, action}, role: :playtest)
      |> PremiseCheck.Step.check()
      |> Rolls.apply()

    [raw | _] = extraction.actions
    {raw, turn.outcome.handler}
  end

  describe "through the turn" do
    setup do
      {:ok, session} = Sessions.create_session(%{name: "Places", adventure_id: "tin_valley"})
      %{session: session}
    end

    # {text, action type, target}, from main. A move that the chronicle did
    # not read as `/go` plays as words (#947): the turn narrates it and
    # moves no one. The heuristic reading still names the place.
    for {text, type, target} <- [
          {"I head out to the west road", :move, @west_road},
          {"I throw a log on the fire to cut off the chill", :other, nil},
          {"I step out into the square", :move, @square},
          {"I head out toward the market square to claim the orc nest job", :move, @square},
          {"I go to the square and then up to the cut", :move, @square}
        ] do
      @case {text, type, target}
      test text, %{session: session} do
        {text, type, target} = @case
        {raw, h} = play(session, text)
        assert {raw.action_type, raw.target} == {type, target}
        assert {h.handler, h.state_hints} == {"narrate", %{}}
        assert session.world_state["location_id"] == Ids.start_place_id()
      end
    end
  end

  # A pure world: "hall" is one hop from "inn" and "far_hall" is two, and both
  # are called "the hall".
  @world %{
    "locations" => %{
      "inn" => %{"exits" => ["hall", "yard"]},
      "hall" => %{"name" => "Hall", "aliases" => ["the hall"], "exits" => ["inn", "far_hall"]},
      "far_hall" => %{"name" => "Far hall", "aliases" => ["the hall"], "exits" => ["hall"]},
      "yard" => %{
        "name" => "Yard",
        "aliases" => ["the yard", "the yard gate"],
        "exits" => ["inn"]
      }
    }
  }

  test "at the same position the nearer place comes first (hops break the tie)" do
    assert Movement.mentioned_places(@world, "inn", "I go to the hall") ==
             [{"hall", 8}, {"far_hall", 8}, {"hall", 12}]

    assert Movement.mentioned_places(@world, "inn", "I go to the far hall") == [{"far_hall", 12}]
  end

  test "earliest first, the longer term first at one position" do
    assert Movement.mentioned_places(@world, "inn", "I walk out to the yard gate") ==
             [{"yard", 14}, {"yard", 14}, {"yard", 18}]

    assert Movement.mentioned_places(@world, "inn", "I head to the yard, then to the hall") ==
             [{"yard", 10}, {"yard", 14}, {"hall", 28}, {"far_hall", 28}, {"hall", 32}]
  end

  test "no lead-in word or no text: no place" do
    assert Movement.mentioned_places(@world, "inn", "Tell me about the hall") == []
    assert Movement.mentioned_places(@world, "inn", nil) == []
  end
end
