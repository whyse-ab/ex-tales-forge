defmodule TalesForge.Game.Rules.CataloguePricesCharacterizationTest do
  # Pins Prices by_amount before refactor round 2 PR 11. Give is a chronicle command (#920).
  use ExUnit.Case, async: true

  alias TalesForge.World.Prices

  @agents [
    %{
      role: :here,
      facts: [
        %{"aliases" => ["stew"], "copper" => 5, "item" => "Bowl of stew", "kind" => "price"},
        %{"aliases" => ["ale"], "copper" => 2, "item" => "Mug of ale", "kind" => "price"},
        %{"aliases" => ["room"], "copper" => 30, "item" => "Private room", "kind" => "price"},
        %{"aliases" => ["bread"], "copper" => 1, "item" => "Bread", "kind" => "price"}
      ]
    }
  ]
  @purse %{"character" => %{"coins" => %{"silver" => 5}}}

  @paid [
    {"I pay five copper for the stew", {["Purchase: Bowl of stew, 5 copper, paid (server)"], 5}},
    {"I place five copper coins on the bar",
     {["Purchase: Bowl of stew, 5 copper, paid (server)"], 5}},
    {"I pay seven copper for the stew",
     {[
        "Purchase: Bowl of stew, 5 copper, paid (server)",
        "Purchase: Mug of ale, 2 copper, paid (server)"
      ], 7}},
    {"Two copper it is for the ale, and the stew sounds good.",
     {["Purchase: Mug of ale, 2 copper, paid (server)"], 2}},
    {"I pay three silver and five copper for the room and the stew",
     {[
        "Purchase: Bowl of stew, 5 copper, paid (server)",
        "Purchase: Private room, 3 silver, paid (server)"
      ], 35}},
    {"I pay for the room", {["Purchase: Private room, 3 silver, paid (server)"], 30}},
    {"How much is the ale?", {["Price: Mug of ale, 2 copper"], 0}},
    {"I pay nine copper for the ale and the stew",
     {[
        "Purchase: Bowl of stew, 5 copper, paid (server)",
        "Purchase: Mug of ale, 2 copper, paid (server)"
      ], 7}},
    {"I pay three copper for the ale",
     {[
        "Purchase: Mug of ale, 2 copper, paid (server)",
        "Purchase: Bread, 1 copper, paid (server)"
      ], 3}},
    {"I pay one gold for the bread", {["Purchase: Bread, 1 copper, paid (server)"], 1}},
    {"I pay 3 copper for the ale and bread and stew",
     {[
        "Purchase: Mug of ale, 2 copper, paid (server)",
        "Purchase: Bread, 1 copper, paid (server)"
      ], 3}},
    {"I pay four copper for the bread", {["Purchase: Bread, 1 copper, paid (server)"], 1}},
    {"I pay 40 copper for the stew", {["Purchase: Bowl of stew, 5 copper, paid (server)"], 5}}
  ]

  test "prices: the amount handed over picks what is paid for" do
    for {text, expected} <- @paid do
      turn = %Prices.Turn{raw_action: text}
      assert Prices.resolve(@agents, @purse, turn) == expected, text
    end
  end
end
