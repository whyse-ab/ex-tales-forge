defmodule TalesForge.Game.Chronicle.NamesTest do
  # #1031: a stranger is given by appearance only, with no role.
  use ExUnit.Case, async: true

  alias TalesForge.Game.Chronicle.Names

  @world [
    %{"fact" => "place", "id" => "inn", "name" => "Valley Inn", "exits" => []},
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{
      "fact" => "thing",
      "id" => "brenna",
      "name" => "Brenna Holt",
      "kind" => "person",
      "role" => "innkeep",
      "appearance" => "A stout woman in her forties"
    },
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"}
  ]

  defp rows(extra \\ []),
    do: Enum.map(@world ++ extra, &%{kind: "chronicle.fact", tick: 0, actor: nil, payload: &1})

  test "people/2 gives a stranger by appearance, with no role" do
    assert Names.people(rows(), "gavin") == ["A stout woman in her forties"]
  end

  test "people/2 gives a known person by name, with the role" do
    knows = %{"fact" => "knows", "who" => "gavin", "person" => "brenna"}
    assert Names.people(rows([knows]), "gavin") == ["Brenna Holt, the innkeep"]
  end
end
