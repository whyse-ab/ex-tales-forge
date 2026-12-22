defmodule TalesForge.Game.Chronicle.SkillsPickTest do
  @moduledoc """
  Issue #980: `/skills`, and a locked crate (a smart object) that offers
  `/pick` to a character with lockpicking and lockpicks. No Jev, no LLM.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario

  doctest TalesForge.Game.Chronicle.SkillRows

  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Skills

  defp person(id, place, skills, stats \\ %{"DEX" => 14}) do
    [
      %{"fact" => "thing", "id" => id, "name" => String.capitalize(id), "kind" => "person"},
      %{"fact" => "at", "thing" => id, "place" => place},
      %{"fact" => "skills", "who" => id, "skills" => skills, "stats" => stats}
    ]
  end

  defp picks(id),
    do: [%{"fact" => "at", "thing" => "lockpicks", "place" => id, "quantity" => 1}]

  # Gavin (a thief) and Rusk (an NPC thief) carry lockpicks. Cobb has
  # lockpicks and no lockpicking. Mira has lockpicking and no lockpicks. Tam
  # is a thief on the road. The locked crate in the adit holds a rope.
  defp world do
    [
      %{"fact" => "place", "id" => "adit", "name" => "Old adit", "exits" => ["road"]},
      %{"fact" => "place", "id" => "road", "name" => "West road", "exits" => ["adit"]},
      %{"fact" => "thing", "id" => "lockpicks", "name" => "lockpicks", "kind" => "item"},
      %{"fact" => "thing", "id" => "rope", "name" => "rope", "kind" => "item"},
      %{"fact" => "thing", "id" => "crate", "name" => "crate", "kind" => "container"},
      %{"fact" => "at", "thing" => "crate", "place" => "adit"},
      %{"fact" => "closed", "thing" => "crate"},
      %{"fact" => "locked", "thing" => "crate"},
      %{"fact" => "at", "thing" => "rope", "place" => "crate", "quantity" => 1}
    ] ++
      person("gavin", "adit", %{"lockpicking" => 12, "stealth" => 9}) ++
      picks("gavin") ++
      person("rusk", "adit", %{"lockpicking" => 8}) ++
      picks("rusk") ++
      person("cobb", "adit", %{"haggle" => 6}) ++
      picks("cobb") ++
      person("mira", "adit", %{"lockpicking" => 10}) ++
      person("tam", "road", %{"lockpicking" => 10}) ++ picks("tam")
  end

  defp menu(s, who), do: s |> rows() |> Allowed.commands(who) |> Map.fetch!(:verbs) |> verbs()
  defp chips(s, who), do: s |> rows() |> Allowed.allowed(who) |> verbs()
  defp verbs(list), do: Enum.map(list, & &1.verb)

  # The next d20 roll of this process is `n`: the engine draws its roll from
  # `:rand`, so a seed fixes it with no flag.
  defp next_roll(n) do
    seed = Enum.find(1..10_000, &(:rand.seed(:exsss, {&1, 7, 7}) && :rand.uniform(20) == n))
    :rand.seed(:exsss, {seed, 7, 7})
  end

  test "/skills lists the skills of the actor, and of an NPC, and books nothing" do
    s = new(world(), as: "gavin") |> play(["/skills"])
    assert_reply(s, "Your skills: Lockpicking 14, Stealth 11.")
    assert_no_booking(s)

    s = play(s, [{"cobb", "/skills"}])
    assert_reply(s, "Your skills: Haggle 6.")
  end

  test "/skills shows the same labels and levels as the Character tab (#1028)" do
    # Elara Voss at the start of a fresh tale (crossroads_ledger).
    elara = %{
      "skills" => %{"insight" => 2, "persuasion" => 3, "stealth" => 2, "melee_combat" => 1},
      "stats" => %{"STR" => 12, "DEX" => 14, "CON" => 11, "INT" => 13, "WIS" => 12, "CHA" => 14}
    }

    s =
      new(person("elara", "adit", elara["skills"], elara["stats"]), as: "elara")
      |> play(["/skills"])

    assert_reply(s, "Your skills: Insight 3, Melee combat 2, Persuasion 5, Stealth 4.")

    tab =
      Enum.map_join(
        TalesForgeWeb.PlayComponents.skill_rows(elara),
        ", ",
        &"#{&1.label} #{&1.effective}"
      )

    assert_reply(s, "Your skills: #{tab}.")
  end

  test "/skills is always in the menu and the chips" do
    s = new(world(), as: "cobb")
    assert "/skills" in menu(s, "cobb")
    assert "/skills" in chips(s, "tam")
  end

  test "the crate offers /pick to a player and an NPC with lockpicking and lockpicks here" do
    s = new(world(), as: "gavin")

    for who <- ~w(gavin rusk) do
      assert "/pick" in menu(s, who)
      assert "/pick" in chips(s, who)
    end

    for who <- ~w(cobb mira tam) do
      refute "/pick" in menu(s, who)
      refute "/pick" in chips(s, who)
    end
  end

  test "/look shows the crate, and not its lock" do
    s = new(world(), as: "gavin") |> play(["/look"])
    assert_reply(s, "You see: crate.")
    refute elem(TalesForge.Scenario.last(s).outcome, 1) =~ "locked"
  end

  test "a good roll unlocks and opens the crate; then it offers nothing and its rope can be taken" do
    s = new(world(), as: "gavin")
    next_roll(3)
    s = play(s, ["/pick"])

    assert_reply(s, "You pick the lock of the crate (roll 3 vs lockpicking 12: success).")

    assert_booked(s, [
      %{"fact" => "check", "who" => "gavin", "roll" => 3, "outcome" => "success"},
      %{"fact" => "unlocked", "thing" => "crate"},
      %{"fact" => "open", "thing" => "crate"}
    ])

    r = rows(s)
    assert Containers.open?(r, "crate")
    refute Containers.locked?(r, "crate")
    refute "/pick" in menu(s, "gavin")
    refute "/pick" in chips(s, "rusk")

    s = play(s, ["/look"])
    assert_reply(s, "You see: crate.")

    s = play(s, ["/pick up rope"])
    assert_reply(s, "You pick up the rope from the crate.")
    assert_holds(s, :actor, [{"rope", 1}])
  end

  test "a bad roll or a low level leaves the crate locked and closed" do
    s = new(world(), as: "gavin")
    next_roll(20)
    s = play(s, ["/pick"])
    assert_reply(s, "The lock of the crate holds (roll 20 vs lockpicking 12: failure).")
    assert_booked(s, [%{"fact" => "check", "roll" => 20, "outcome" => "failure"}])

    s = seed(s, person("gavin", "adit", %{"lockpicking" => 1}, %{"DEX" => 10}))
    next_roll(15)
    s = play(s, ["/pick"])

    assert_booked(s, [
      %{"fact" => "check", "roll" => 15, "effective" => -1, "outcome" => "failure"}
    ])

    r = rows(s)
    assert Containers.locked?(r, "crate")
    refute Containers.open?(r, "crate")
    assert Facts.quantity(r, "rope", "crate") == 1
  end

  test "/pick is refused with a plain reason when it is not offered, and changes nothing" do
    s = new(world(), as: "cobb") |> play(["/pick"])
    assert_refused(s, "you have no skill in lockpicking")

    s = play(s, [{"mira", "/pick"}])
    assert_refused(s, "you carry no lockpicks")

    s = play(s, [{"tam", "/pick"}])
    assert_refused(s, "nothing here can be used with /pick")

    assert Containers.locked?(rows(s), "crate")
  end

  test "a Tin Valley tale starts with a locked crate in the old adit, and the skills of each character" do
    s = new(:tin_valley)
    r = rows(s)

    assert Containers.holder(r, "crate") == "old_adit"
    assert Containers.locked?(r, "crate")
    refute Containers.open?(r, "crate")
    assert Facts.quantity(r, "quills_letter", "crate") == 1

    for who <- Facts.people(r), do: assert(map_size(Skills.sheet(r, who)["stats"]) > 0)
    assert Enum.any?(Facts.people(r), &(Skills.sheet(r, &1)["skills"] != %{}))
  end
end
