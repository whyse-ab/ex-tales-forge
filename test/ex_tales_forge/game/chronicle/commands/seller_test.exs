defmodule TalesForge.Game.Chronicle.Commands.SellerTest do
  @moduledoc "#1094 (decision 0082): the seller of a `/buy` with no person named. Pure."
  use ExUnit.Case, async: true

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands

  defp person(id, name) do
    [
      %{"fact" => "thing", "id" => id, "name" => name, "kind" => "person"},
      %{"fact" => "at", "thing" => id, "place" => "valley_inn"}
    ]
  end

  defp price(seller, item),
    do: %{"fact" => "price", "seller" => seller, "item" => item, "copper" => 30}

  defp inn(facts) do
    Chronicle.rows(
      [
        %{"fact" => "place", "id" => "valley_inn", "name" => "Valley Inn"},
        %{"fact" => "thing", "id" => "ale", "name" => "ale", "kind" => "item"},
        %{"fact" => "thing", "id" => "stew", "name" => "stew", "kind" => "item"},
        %{"fact" => "purse", "who" => "me", "copper" => 100}
      ] ++ person("me", "Me") ++ facts
    )
  end

  defp buy(rows), do: Commands.parse({rows, "me"}, "/buy ale")

  test "the one person here who stocks the item is the seller" do
    rows =
      inn(person("brenna", "Brenna Holt") ++ person("marit", "Marit") ++ [price("brenna", "ale")])

    assert {:ok, %Command{verb: :buy, who: "brenna", what: {_want, "ale"}}} = buy(rows)
  end

  test "with two people here who stock the item, the buy asks and lists them" do
    rows =
      inn(
        person("brenna", "Brenna Holt") ++
          person("tam", "Tam") ++ [price("brenna", "ale"), price("tam", "ale")]
      )

    assert {:clarify, %{verb: "buy", argument: :person, problem: :missing, options: options}} =
             buy(rows)

    assert Enum.sort(options) == ["Brenna Holt", "Tam"]
  end

  test "with nobody here who stocks the item, the one trader here is the seller" do
    rows =
      inn(
        person("brenna", "Brenna Holt") ++ person("marit", "Marit") ++ [price("brenna", "stew")]
      )

    assert {:ok, %Command{who: "brenna"}} = buy(rows)
  end

  test "with no trader here, or several traders and no stocker, the buy asks" do
    assert {:clarify, %{argument: :person, options: []}} = buy(inn(person("marit", "Marit")))

    rows =
      inn(
        person("brenna", "Brenna Holt") ++
          person("tam", "Tam") ++ [price("brenna", "stew"), price("tam", "stew")]
      )

    assert {:clarify, %{argument: :person, options: []}} = buy(rows)
  end

  test "a named person stays the seller" do
    rows = inn(person("brenna", "Brenna Holt") ++ person("tam", "Tam") ++ [price("tam", "ale")])

    assert {:ok, %Command{who: "brenna"}} = Commands.parse({rows, "me"}, "/buy ale from brenna")
  end
end
