defmodule TalesForge.Game.Chronicle.SearchTest do
  @moduledoc """
  Issue #1305 (decisions 0060 and 0138): a player searches a place for hidden
  containers and items. Boundary tests through `Talk.player/3` with the Talk
  stub. The world is a test fixture with its own ids (decision 0125).
  """
  # async: false - uses the Talk stub and seeds :rand in the test process
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Chronicle.TalkStub

  # A hall with a hidden open crate (spot "behind the bar") that holds a gem,
  # and a hidden loose key under the rug. The yard has nothing hidden.
  defp fixture(hall_hidden?) do
    hidden =
      if hall_hidden? do
        [
          %{"fact" => "thing", "id" => "crate", "name" => "crate", "kind" => "container"},
          %{"fact" => "at", "thing" => "crate", "place" => "hall"},
          %{"fact" => "hidden", "thing" => "crate", "spot" => "behind the bar"},
          %{"fact" => "thing", "id" => "gem", "name" => "gem", "kind" => "item"},
          %{"fact" => "at", "thing" => "gem", "place" => "crate", "quantity" => 1},
          %{"fact" => "thing", "id" => "key", "name" => "key", "kind" => "item"},
          %{"fact" => "at", "thing" => "key", "place" => "hall", "quantity" => 1},
          %{"fact" => "hidden", "thing" => "key", "spot" => "under the rug"}
        ]
      else
        []
      end

    [
      %{"fact" => "place", "id" => "hall", "name" => "Hall", "exits" => ["yard"]},
      %{"fact" => "place", "id" => "yard", "name" => "Yard", "exits" => ["hall"]},
      %{"fact" => "thing", "id" => "robin", "name" => "Robin", "kind" => "person"},
      %{"fact" => "at", "thing" => "robin", "place" => "hall"},
      %{
        "fact" => "skills",
        "who" => "robin",
        "skills" => %{"insight" => 5},
        "stats" => %{"WIS" => 12}
      }
    ] ++ hidden
  end

  setup do
    TalkStub.put(:pid, self())

    TalkStub.put(:reads, %{
      "I search the place" => "/search",
      "I look for anything hidden" => "/search",
      "I check behind the counter" => "/search",
      "I look behind the stove" => "/search"
    })

    :ok
  end

  defp start(hall_hidden? \\ true), do: new(fixture(hall_hidden?), as: "robin")

  # The next d20 roll of this process is `n`.
  defp next_roll(n) do
    seed = Enum.find(1..10_000, &(:rand.seed(:exsss, {&1, 7, 7}) && :rand.uniform(20) == n))
    :rand.seed(:exsss, {seed, 7, 7})
  end

  defp say(s, text), do: Talk.player(s.session, s.actor, text)
  defp reply(said), do: said.outcome |> elem(1)
  defp narrator(said), do: inspect(said.narration)

  defp facts(s, name), do: Facts.facts(rows(s), name)

  defp look(s) do
    said = say(s, "/look")
    reply(said)
  end

  defp revealed_to(s, thing),
    do: Enum.any?(facts(s, "revealed"), &(&1["thing"] == thing and &1["who"] == s.actor))

  test "1. before any search, /look does not name a hidden container or item" do
    s = start()
    text = look(s)
    refute text =~ "crate"
    refute text =~ "key"
    refute text =~ "gem"
  end

  test "2. a passing broad search reveals the hidden things, and /look and /pick up see them" do
    s = start()
    next_roll(1)
    said = say(s, "I search the place")

    assert revealed_to(s, "crate")
    assert revealed_to(s, "key")
    assert reply(said) =~ "crate"
    assert reply(said) =~ "key"

    text = look(s)
    assert text =~ "crate"
    assert text =~ "key"

    picked = say(s, "/pick up gem")
    assert elem(picked.outcome, 0) == :ok
    assert Containers.holder(rows(s), "gem") == s.actor

    picked = say(s, "/pick up key")
    assert elem(picked.outcome, 0) == :ok
    assert Containers.holder(rows(s), "key") == s.actor
  end

  test "3. a failing broad search keeps things hidden and leaks nothing, and a repeat books no roll" do
    s = start()
    next_roll(20)
    said = say(s, "I search the place")
    failed = reply(said)

    refute revealed_to(s, "crate")
    refute revealed_to(s, "key")
    assert failed == "You search, and you find nothing."

    for word <- ["crate", "key", "gem", "hidden"] do
      refute String.contains?(String.downcase(failed), word), word
      refute String.contains?(String.downcase(narrator(said)), word), word
    end

    checks = facts(s, "check")
    assert length(checks) == 1

    again = say(s, "I search the place")
    assert facts(s, "check") == checks
    assert reply(again) =~ "nothing new"
    refute revealed_to(s, "crate")
  end

  test "4. after a failed broad search, a targeted search naming the spot reveals the thing" do
    s = start()
    next_roll(20)
    say(s, "I search the place")
    refute revealed_to(s, "crate")

    said = say(s, "I check behind the counter")
    assert revealed_to(s, "crate")
    assert reply(said) =~ "crate"
    assert look(s) =~ "crate"
  end

  test "5. /search in a place with nothing hidden reads the same as a failed search" do
    s = start()
    next_roll(20)
    failed = reply(say(s, "I search the place"))

    empty = start(false)
    said = say(empty, "/search")
    assert reply(said) == failed
  end

  test "6. /search behind the counter as a slash command follows the targeted rules" do
    s = start()
    next_roll(20)
    say(s, "I search the place")

    said = say(s, "/search behind the counter")
    assert revealed_to(s, "crate")
    assert reply(said) =~ "crate"
  end

  test "7. a targeted search of a different spot rolls with a bonus and reveals only on a pass" do
    s = start()
    next_roll(20)
    failed = reply(say(s, "/search behind the stove"))

    refute revealed_to(s, "crate")
    assert failed == "You search, and you find nothing."
    assert [%{"search" => "targeted", "outcome" => "failure"} = check] = facts(s, "check")

    plain = start()
    next_roll(20)
    say(plain, "/search")
    [%{"search" => "broad"} = broad] = facts(plain, "check")
    assert check["effective"] == broad["effective"] + 2

    pass = start()
    next_roll(1)
    said = say(pass, "I look behind the stove")
    assert revealed_to(pass, "crate")
    assert reply(said) =~ "crate"
    assert [%{"search" => "targeted", "outcome" => "success"}] = facts(pass, "check")
  end
end
