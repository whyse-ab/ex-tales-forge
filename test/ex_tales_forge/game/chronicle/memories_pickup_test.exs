defmodule TalesForge.Game.Chronicle.MemoriesPickupTest do
  @moduledoc """
  Issue #1188: picking up a clue from the waxed cloth bundle in the Old mine
  tunnel books an earned memory and puts the item appearance and the INT cue
  nudge in the per-turn GM context. Coin memories use the fewest coins.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Memories
  alias TalesForge.Game.Context.Clues
  alias TalesForge.Game.Context.Reasoning

  doctest Clues

  defp at_old_adit do
    s = new(:tin_valley)
    seed(s, [%{"fact" => "at", "thing" => s.actor, "place" => "old_adit"}])
  end

  test "picking up the pin and the tally slip from the bundle books earned memories" do
    s = play(at_old_adit(), ["/pick up water-gate pin", "/pick up guild tally slip"])
    keys = for m <- Facts.facts(rows(s), "memory"), m["key"], do: m["key"]

    assert "item:water_gate_pin" in keys
    assert "item:guild_tally_slip" in keys
  end

  test "the GM context of a pickup turn has the item appearance and the INT cue nudge" do
    s = at_old_adit()
    count = length(rows(s))
    all = s |> play(["/pick up water-gate pin"]) |> rows()

    {chronicle, new} = Enum.split(all, count)
    clues = Clues.of_turn(%{chronicle: chronicle, facts: new, intent: nil})
    assert [%{"name" => "Iron water-gate pin", "appearance" => appearance}] = clues
    assert appearance == "an oiled iron water-gate pin wrapped in waxed cloth"

    text = Clues.section(%{clues: clues})
    assert text =~ appearance
    assert text =~ "INT reasoning cue"
  end

  test "an inspected item target is a clue of the turn" do
    rows = rows(at_old_adit())
    assert [%{"name" => "Stamped Guild tally slip"}] = Clues.items(rows, ["guild_tally_slip"])
    assert Clues.items(rows, ["old_adit"]) == []
  end

  test "of_turn/1 keeps the target of an inspect action and drops other item actions" do
    rows = rows(at_old_adit())

    turn =
      &%{
        chronicle: rows,
        facts: [],
        intent: %{action: %{action_type: &1, target: "guild_tally_slip"}}
      }

    assert [%{"name" => "Stamped Guild tally slip"}] = Clues.of_turn(turn.(:observe))

    for type <- [:drop, :give, :sell] do
      assert Clues.of_turn(turn.(type)) == []
    end
  end

  test "the INT cue covers inspect and pickup" do
    for int <- [8, 12, 14, 17] do
      assert Reasoning.cue(int) =~ "inspects or picks up a clue, a notable item"
    end
  end

  test "a tip of 10 copper is said in the fewest coins" do
    start = [
      %{"fact" => "thing", "id" => "pc", "name" => "Tam", "kind" => "person"},
      %{"fact" => "player", "who" => "pc"},
      %{"fact" => "thing", "id" => "elin", "name" => "Elin Harrow", "kind" => "person"},
      %{"fact" => "purse", "who" => "pc", "copper" => 50},
      %{"fact" => "purse", "who" => "elin", "copper" => 0}
    ]

    tip = [
      %{"fact" => "purse", "who" => "pc", "copper" => 40},
      %{"fact" => "purse", "who" => "elin", "copper" => 10}
    ]

    assert [%{payload: %{"text" => "You gave 1 silver to Elin Harrow."}}] =
             Memories.earned(Chronicle.rows(start), Chronicle.rows(tip))
  end
end
