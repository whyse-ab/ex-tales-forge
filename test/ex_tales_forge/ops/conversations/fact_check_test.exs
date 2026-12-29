defmodule TalesForge.Ops.Conversations.FactCheckTest do
  use ExUnit.Case, async: true

  alias TalesForge.Ops.Conversations.FactCheck

  doctest FactCheck

  @stew [%{"id" => "stew_bowl", "name" => "Bowl of Stew", "price_copper" => 5}]

  test "a matching price gives an empty list" do
    assert FactCheck.check("five copper for stew", @stew) == []
  end

  test "a different price flags the stated and offered amounts" do
    assert FactCheck.check("two coppers for stew", @stew) == [
             "Says stew costs 2 copper; offer is 5 copper."
           ]
  end

  test "a key word matches the offer within its own sentence" do
    assert FactCheck.check("two coppers for a bowl. The stew is warm.", @stew) == [
             "Says bowl costs 2 copper; offer is 5 copper."
           ]

    assert FactCheck.check("two coppers for this. Stew is warm.", @stew) == []
  end

  test "a key word of the id matches the offer" do
    offers = [%{"id" => "stew_bowl", "name" => "Soup", "price_copper" => 5}]

    assert FactCheck.check("Bowl costs 2 copper.", offers) == [
             "Says bowl costs 2 copper; offer is 5 copper."
           ]
  end

  test "an amount without an offer gives an empty list" do
    assert FactCheck.check("Two coppers, friend.", @stew) == []
  end

  test "a silver converts to copper and keeps its money format" do
    assert FactCheck.check("a silver for stew", @stew) == [
             "Says stew costs 1 silver; offer is 5 copper."
           ]

    assert FactCheck.check("an silver for stew", @stew) == [
             "Says stew costs 1 silver; offer is 5 copper."
           ]
  end

  test "a coin amount without a price cue gives an empty list" do
    assert FactCheck.check("Stew is the only thing worth a copper.", @stew) == []
  end

  test "the offers come from the stored stock of both characters" do
    first = %{"name" => "Soup", "price_copper" => 3}
    second = %{"name" => "Bread", "price_copper" => 4}

    setups = %{
      "a" => %{"data" => %{"stock" => [first]}},
      "b" => %{"data" => %{"stock" => [second]}}
    }

    assert FactCheck.offers(setups) == [first, second]
    assert FactCheck.offers(%{"a" => %{"data" => %{}}, "b" => %{"data" => %{}}}) == []
  end
end
