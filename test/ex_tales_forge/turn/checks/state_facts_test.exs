defmodule TalesForge.Turn.Checks.StateFactsTest do
  use ExUnit.Case, async: true

  alias TalesForge.Turn.Checks.StateFacts

  doctest StateFacts
  doctest StateFacts.Who

  # Gentry's character in playtest session 6e3b9541 (card 1, h-qa13/h-qa16).
  @gentry %{
    "name" => "GentryQa1026",
    "coins" => %{"silver" => 49, "copper" => 8},
    "inventory" => [
      %{"id" => "travel_cloak", "name" => "travel cloak"},
      %{"id" => "hunting_knife", "name" => "hunting knife", "quantity" => 1}
    ]
  }

  test "h-qa13/h-qa16: the coins and the pack, as the sheet has them" do
    assert StateFacts.lines(StateFacts.build(@gentry)) == [
             "The player character is GentryQa1026.",
             "Coins: 0g 49s 8c",
             "Pack: travel cloak, hunting knife"
           ]
  end

  test "an empty pack and purse are stated, not left out" do
    assert StateFacts.lines(StateFacts.build(%{})) == [
             "Coins: 0g 0s 0c",
             "Pack: empty"
           ]
  end

  test "more than one of an item gives the count" do
    character = %{"inventory" => [%{"id" => "torch", "name" => "torch", "quantity" => 3}]}
    assert "Pack: torch (3)" in StateFacts.lines(StateFacts.build(character))
  end

  test "a man or woman line comes from sex, or from an old pronouns value, else the name only" do
    assert "The player character Gav is a man (he/him)." in StateFacts.lines(
             StateFacts.build(%{"name" => "Gav", "sex" => "male"})
           )

    assert "The player character Brin is a woman (she/her)." in StateFacts.lines(
             StateFacts.build(%{"name" => "Brin", "pronouns" => "she/her"})
           )

    assert "The player character is Tam." in StateFacts.lines(
             StateFacts.build(%{"name" => "Tam", "pronouns" => "they/them"})
           )

    assert "The player character Gav is a man (he/him)." in StateFacts.lines(
             StateFacts.build(%{"name" => "Gav", "sex" => "male", "pronouns" => "she/her"})
           )
  end

  test "with no name the who line is left out, even if a sex is set" do
    lines = StateFacts.lines(StateFacts.build(%{"sex" => "male"}))
    refute Enum.any?(lines, &String.starts_with?(&1, "The player character"))
    assert hd(lines) == "Coins: 0g 0s 0c"
  end
end
