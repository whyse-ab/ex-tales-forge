defmodule TalesForge.Game.Rules.CataloguePricesCharacterizationTest do
  # Pins Prices by_amount before refactor round 2 PR 11. Give is a ledger command (#920).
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
    {"I pay five copper for the stew",
     {%{"character" => %{"coins" => %{"copper" => 5, "silver" => 4}}},
      ["Purchase: Bowl of stew, 5 copper, paid (server)"]}},
    {"I place five copper coins on the bar",
     {%{"character" => %{"coins" => %{"copper" => 5, "silver" => 4}}},
      ["Purchase: Bowl of stew, 5 copper, paid (server)"]}},
    {"I pay seven copper for the stew",
     {%{"character" => %{"coins" => %{"copper" => 3, "silver" => 4}}},
      [
        "Purchase: Bowl of stew, 5 copper, paid (server)",
        "Purchase: Mug of ale, 2 copper, paid (server)"
      ]}},
    {"Two copper it is for the ale, and the stew sounds good.",
     {%{"character" => %{"coins" => %{"copper" => 8, "silver" => 4}}},
      ["Purchase: Mug of ale, 2 copper, paid (server)"]}},
    {"I pay three silver and five copper for the room and the stew",
     {%{"character" => %{"coins" => %{"copper" => 5, "silver" => 1}}},
      [
        "Purchase: Bowl of stew, 5 copper, paid (server)",
        "Purchase: Private room, 3 silver, paid (server)"
      ]}},
    {"I pay for the room",
     {%{"character" => %{"coins" => %{"silver" => 2}}},
      ["Purchase: Private room, 3 silver, paid (server)"]}},
    {"How much is the ale?",
     {%{"character" => %{"coins" => %{"silver" => 5}}}, ["Price: Mug of ale, 2 copper"]}},
    {"I pay nine copper for the ale and the stew",
     {%{"character" => %{"coins" => %{"copper" => 3, "silver" => 4}}},
      [
        "Purchase: Bowl of stew, 5 copper, paid (server)",
        "Purchase: Mug of ale, 2 copper, paid (server)"
      ]}},
    {"I pay three copper for the ale",
     {%{"character" => %{"coins" => %{"copper" => 7, "silver" => 4}}},
      [
        "Purchase: Mug of ale, 2 copper, paid (server)",
        "Purchase: Bread, 1 copper, paid (server)"
      ]}},
    {"I pay one gold for the bread",
     {%{"character" => %{"coins" => %{"copper" => 9, "silver" => 4}}},
      ["Purchase: Bread, 1 copper, paid (server)"]}},
    {"I pay 3 copper for the ale and bread and stew",
     {%{"character" => %{"coins" => %{"copper" => 7, "silver" => 4}}},
      [
        "Purchase: Mug of ale, 2 copper, paid (server)",
        "Purchase: Bread, 1 copper, paid (server)"
      ]}},
    {"I pay four copper for the bread",
     {%{"character" => %{"coins" => %{"copper" => 9, "silver" => 4}}},
      ["Purchase: Bread, 1 copper, paid (server)"]}},
    {"I pay 40 copper for the stew",
     {%{"character" => %{"coins" => %{"copper" => 5, "silver" => 4}}},
      ["Purchase: Bowl of stew, 5 copper, paid (server)"]}}
  ]

  test "prices: the amount handed over picks what is paid for" do
    for {text, expected} <- @paid do
      turn = %Prices.Turn{world_before: @purse, raw_action: text}
      assert Prices.resolve(@agents, @purse, turn) == expected, text
    end
  end
end
