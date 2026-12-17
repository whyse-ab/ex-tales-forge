defmodule TalesForge.Game.Chronicle.Commands.LookTest do
  @moduledoc """
  Issue #1022 (decision 0064): `/look` is a casual glance. It shows
  appearances, never the contents of a container, stock counts, moods or
  hidden things. No Jev, no LLM.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario

  alias TalesForge.Game.Chronicle.Start
  alias TalesForge.Game.Chronicle.Start.Places

  defp reply(s), do: elem(TalesForge.Scenario.last(s).outcome, 1)

  test "/look at the Valley Inn start gives the room, the people and the bar counter by appearance" do
    text = :tin_valley |> new() |> play(["/look"]) |> reply()

    assert text =~ "A smoky common room with low beams"
    assert text =~ "rolled sleeves dusted with flour"
    assert text =~ "a worn bar lined with mugs"
    assert text =~ "a wide stone hearth"

    for shown <- ["On the bar counter", "72", "Ale", "Bowl of Stew", "troubled"],
        do: refute(text =~ shown, shown)
  end

  test "/look names a person that the character knows, and gives an unknown person by appearance (#1023)" do
    s = new(:tin_valley)
    brenna = TalesForge.Game.Chronicle.Session.id(s.session, "innkeep")

    text =
      s
      |> seed([%{"fact" => "knows", "who" => s.actor, "person" => brenna}])
      |> play(["/look"])
      |> reply()

    assert text =~ "Brenna Holt"
    refute text =~ "rolled sleeves dusted with flour"
    assert text =~ "in a grey shawl, ink on her thumb"
    refute text =~ "Marit Harrow"
  end

  test "/look at the Valley Inn start names neither the chest nor the lockbox (decision 0060)" do
    text = :tin_valley |> new() |> play(["/look"]) |> reply()

    refute text =~ "chest"
    refute text =~ "lockbox"
  end

  test "a place with no appearance uses its blurb, and a container with no appearance uses its name" do
    world = %{
      "locations" => %{
        "yard" => %{"name" => "Inn yard", "blurb" => "Mud and straw.", "containers" => ["barrel"]}
      }
    }

    gavin = %{id: "gavin", name: "Gavin", location_id: "yard", definition: %{}}
    s = world |> Places.of() |> Start.scene([gavin]) |> new(as: "gavin") |> play(["/look"])

    assert reply(s) == "You are in Inn yard. Mud and straw. You see: barrel."
  end

  test "the thing facts of fixtures and containers carry their appearance, not the place fact" do
    world = %{
      "locations" => %{
        "yard" => %{
          "name" => "Inn yard",
          "fixtures" => ["well", "barrel"],
          "containers" => ["barrel"],
          "appearances" => ["well: a mossy stone well", "barrel: a rain barrel"]
        }
      }
    }

    facts = world |> Places.of() |> Start.scene([])
    thing = fn id -> Enum.find(facts, &(&1["fact"] == "thing" and &1["id"] == id)) end

    assert thing.("yard_well")["appearance"] == "a mossy stone well"
    assert thing.("yard_well")["kind"] == "fixture"
    assert thing.("barrel")["appearance"] == "a rain barrel"
    refute thing.("yard_barrel")
    refute Enum.any?(facts, &(&1["fact"] == "place" and Map.has_key?(&1, "appearances")))
  end
end
