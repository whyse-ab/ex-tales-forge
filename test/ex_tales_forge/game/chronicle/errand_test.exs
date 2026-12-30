defmodule TalesForge.Game.Chronicle.ErrandTest do
  use ExUnit.Case, async: true

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle.Errand
  alias TalesForge.World.Locations.{Cell, Grid}

  defp base_input do
    %{
      trust: 0.2,
      mood: "calm",
      agreeableness: 8,
      in_inn?: true,
      at_bar?: true
    }
  end

  test "agrees when trusted, calm, agreeable, in the inn and at the bar" do
    assert {:agree, :willing} = Errand.decide(base_input())
  end

  test "refuses on low trust, unwilling mood, low agreeableness, away from bar or out of inn" do
    assert {:refuse, :low_trust} = Errand.decide(%{base_input() | trust: -0.5})
    assert {:refuse, :mood} = Errand.decide(%{base_input() | mood: "angry"})
    assert {:refuse, :mood} = Errand.decide(%{base_input() | mood: "cornered"})
    assert {:refuse, :mood} = Errand.decide(%{base_input() | mood: "tense"})
    assert {:refuse, :psyche} = Errand.decide(%{base_input() | agreeableness: 2})
    assert {:refuse, :not_at_bar} = Errand.decide(%{base_input() | at_bar?: false})
    assert {:refuse, :not_in_inn} = Errand.decide(%{base_input() | in_inn?: false})
  end

  test "reads agreeableness from character psyche definition" do
    keeper = Ids.character(Ids.keeper_id())

    assert {:agree, :willing} =
             Errand.decide(%{
               trust: 0.0,
               mood: "warm",
               definition: keeper,
               in_inn?: true,
               at_bar?: true
             })

    grumpy = put_in(keeper, ["motivations", "personality_traits", "agreeableness"], 1)

    assert {:refuse, :psyche} =
             Errand.decide(%{
               trust: 0.5,
               mood: "warm",
               definition: grumpy,
               in_inn?: true,
               at_bar?: true
             })
  end

  test "only a whole-word bar next to the keeper counts as at the bar" do
    for {item, aliases, expected} <- [
          {"bar desk", ["bar"], true},
          {"Long Bar", [], true},
          {"barrel", [], false},
          {"barn door", [], false},
          {"crossbar", ["rail"], false}
        ] do
      grid = %Grid{cells: %{{1, 0, 0} => %Cell{item: item, aliases: aliases}}}
      assert Errand.next_to_bar?(grid, {0, 0, 0}) == expected, item
    end

    far = %Grid{cells: %{{2, 0, 0} => %Cell{item: "bar desk", aliases: ["bar"]}}}
    refute Errand.next_to_bar?(far, {0, 0, 0})
  end

  test "tracks open errand and recent arrival from Chronicle rows" do
    sent = %{
      kind: "chronicle.fact",
      tick: 1,
      actor: "keeper-1",
      payload:
        Errand.sent_fact(%{
          character: "keeper-1",
          place: "inn",
          fixture: "hearth",
          requested_by: "pc-1"
        })
    }

    reached = %{
      kind: "chronicle.fact",
      tick: 2,
      actor: "keeper-1",
      payload:
        Errand.reached_fact(%{
          character: "keeper-1",
          place: "inn",
          fixture: "hearth",
          player_present?: false
        })
    }

    said1 = %{
      kind: "chronicle.fact",
      tick: 3,
      actor: "pc-1",
      payload: %{
        "fact" => "said",
        "speaker" => "pc-1",
        "listener" => "keeper-1",
        "words" => "Back"
      }
    }

    said2 = %{
      kind: "chronicle.fact",
      tick: 4,
      actor: "pc-1",
      payload: %{
        "fact" => "said",
        "speaker" => "pc-1",
        "listener" => "keeper-1",
        "words" => "More"
      }
    }

    assert Errand.open_errand([], "keeper-1") == nil
    assert %{"fixture" => "hearth"} = Errand.open_errand([sent], "keeper-1")
    assert Errand.open_errand([sent, reached], "keeper-1") == nil

    assert %{"fixture" => "hearth", "player_present" => false} =
             Errand.recent_arrival([sent, reached], "keeper-1")

    assert %{"fixture" => "hearth", "player_present" => false} =
             Errand.recent_arrival([sent, reached, said1], "keeper-1")

    assert Errand.recent_arrival([sent, reached, said1, said2], "keeper-1") == nil
  end
end
