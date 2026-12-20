defmodule TalesForge.Game.SceneOneTest do
  @moduledoc """
  Issue #1001: the Setup of scene 1, "Marit's terms"
  (`docs/adventures/swords-of-tin-valley/scenes/01-marits-terms.md`), is in a
  new Tin Valley tale. No Jev, no LLM.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario

  alias TalesForge.Game
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Scenario

  @common_room ~w(marit_harrow wil_carrow guild_man elin_harrow ness_corrow aldo_of_brennick)

  test "Marit, Wil, a guild man and the three swords are in the Valley Inn; Lem and the scarred guild man are in the square" do
    s = new(:tin_valley)

    for slug <- @common_room, do: assert(place(s, slug) == "valley_inn", slug)
    for slug <- ~w(lem_drury guild_man_2), do: assert(place(s, slug) == "market_square", slug)
    assert place(s, "stable_lad") == "inn_yard"
  end

  test "the lockbox is in the Valley Inn, hidden, closed and locked, and holds Quill's letter" do
    r = rows(new(:tin_valley))

    assert Containers.holder(r, "lockbox") == "valley_inn"
    refute Containers.open?(r, "lockbox")
    assert Containers.locked?(r, "lockbox")
    assert Facts.quantity(r, "quills_letter", "lockbox") == 1
  end

  test "at the start the player does not perceive the lockbox or the chest, also after /look" do
    s = new(:tin_valley)
    refute_hidden_seen(s)

    s = play(s, ["/look"])
    refute_hidden_seen(s)
    {:ok, text} = Scenario.last(s).outcome
    refute text =~ "lockbox"
    refute text =~ "chest"
  end

  test "at the start the GM narration does not get the lockbox or the chest" do
    s = new(:tin_valley)
    %{narration: narration} = Game.slash_command(s.session, s.actor, "/look")

    assert Enum.any?(narration.perceives.items, &(&1 =~ "worn bar"))
    refute Enum.any?(narration.perceives.items, &(&1 =~ ~r/lockbox|chest/))
  end

  test "after Brenna shows the lockbox and the chest, the player perceives them and /look shows them" do
    s = new(:tin_valley)
    brenna = id(s, "innkeep")

    for thing <- ~w(lockbox chest),
        do: Chronicle.run(s.session, {:reveal, brenna, thing, s.actor})

    seen = Facts.perceives(rows(s), s.actor).items
    assert "lockbox" in seen
    assert "chest" in seen
    refute "Quill's letter" in seen

    s = play(s, ["/look"])
    {:ok, text} = Scenario.last(s).outcome
    assert text =~ "lockbox"
    assert text =~ "chest"
    refute text =~ "letter"
  end

  defp refute_hidden_seen(s) do
    seen = Facts.perceives(rows(s), s.actor).items
    refute "lockbox" in seen
    refute "chest" in seen
  end

  test "Brenna carries the lockbox key; it is not on the bar counter and not for sale" do
    s = new(:tin_valley)
    r = rows(s)
    brenna = id(s, "innkeep")

    assert Facts.quantity(r, "lockbox_key", brenna) == 1
    assert Facts.quantity(r, "lockbox_key", "bar_counter") == 0
    refute "lockbox_key" in Enum.map(Facts.stock(r, brenna), & &1.id)
    assert Facts.price(r, brenna, "lockbox_key") == nil

    s = play(s, ["/buy lockbox key from brenna holt"])
    assert {:refused, _reason} = Scenario.last(s).outcome
    assert Facts.quantity(rows(s), "lockbox_key", brenna) == 1
  end

  test "Osric's purse is 6 gold" do
    s = new(:tin_valley)
    assert Facts.purse(rows(s), id(s, "guild_steward")) == 3000
  end

  test "/pick up lockbox, and /pick up of the letter in it, are refused and move nothing" do
    s = new(:tin_valley) |> play(["/pick up lockbox"])
    assert {:refused, _reason} = Scenario.last(s).outcome
    assert Containers.holder(rows(s), "lockbox") == "valley_inn"

    s = play(s, ["/pick up quill's letter"])
    assert {:refused, _reason} = Scenario.last(s).outcome
    assert Facts.quantity(rows(s), "quills_letter", "lockbox") == 1
  end

  test "when Brenna shows the lockbox, /pick up of the letter is refused: the lockbox is closed" do
    s = new(:tin_valley)
    Chronicle.run(s.session, {:reveal, id(s, "innkeep"), "lockbox", s.actor})

    s = play(s, ["/pick up quill's letter"])
    assert_refused(s, "the lockbox is closed")
    assert Facts.quantity(rows(s), "quills_letter", "lockbox") == 1
  end

  test "Quill's letter is Brenna's: in an open lockbox, /pick up of it is refused" do
    s = new(:tin_valley)

    s =
      s
      |> seed([
        %{"fact" => "revealed", "thing" => "lockbox", "who" => s.actor},
        %{"fact" => "unlocked", "thing" => "lockbox"},
        %{"fact" => "open", "thing" => "lockbox"}
      ])
      |> play(["/pick up quill's letter"])

    assert_refused(s, "that is Brenna Holt's; ask Brenna Holt for it")
    assert Facts.quantity(rows(s), "quills_letter", "lockbox") == 1
  end
end
