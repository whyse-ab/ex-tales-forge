defmodule TalesForge.Game.Chronicle.Commands.ListenerTest do
  @moduledoc "#1010 (decision 0061): who answers a `/say` with no person named. Pure."
  use ExUnit.Case, async: true

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Commands.Listener
  alias TalesForge.Game.Chronicle.Commands.Say

  defp person(id, name, place, traits) do
    [
      %{"fact" => "thing", "id" => id, "name" => name, "kind" => "person"},
      %{"fact" => "at", "thing" => id, "place" => place},
      Map.merge(%{"fact" => "traits", "who" => id}, traits)
    ]
  end

  # The common room of the Valley Inn: Brenna keeps it, a miner and a
  # laborer drink there. Wil has the same extraversion and agreeableness as
  # Brenna, so only the occupation picks her.
  defp inn(people) do
    Chronicle.rows(
      [
        %{"fact" => "place", "id" => "valley_inn", "name" => "Valley Inn", "keeper" => "innkeep"},
        %{"fact" => "place", "id" => "market_square", "name" => "Market Square"}
      ] ++
        person("me", "Me", "valley_inn", %{"occupation" => "adventurer"}) ++
        Enum.flat_map(people, fn {id, name, traits} -> person(id, name, "valley_inn", traits) end)
    )
  end

  @brenna {"brenna", "Brenna Holt",
           %{"occupation" => "innkeep", "extraversion" => 8, "agreeableness" => 8}}
  @wil {"wil", "Wil Carrow",
        %{"occupation" => "laborer", "extraversion" => 8, "agreeableness" => 8}}
  @marit {"marit", "Marit Harrow",
          %{"occupation" => "miner", "extraversion" => 5, "agreeableness" => 3}}

  defp listener(rows, words \\ "Hello") do
    {:ok, command} = Commands.parse({rows, "me"}, "/say " <> words)
    Listener.of(rows, command)
  end

  test "with one other person here, the words go to that person" do
    assert listener(inn([@marit])) == {:ok, "marit"}
  end

  test "in the Valley Inn common room, Brenna answers the room" do
    assert listener(inn([@marit, @wil, @brenna])) == {:room, "brenna"}
  end

  test "with two keepers here, the higher extraversion answers, then the higher agreeableness" do
    {_, _, traits} = @brenna
    shy = {"tam", "Tam Holt", %{traits | "extraversion" => 4}}
    kind = {"ada", "Ada Holt", %{traits | "agreeableness" => 9}}

    assert Listener.answerer(inn([shy, @brenna]), "valley_inn", ["tam", "brenna"]) == "brenna"
    assert Listener.answerer(inn([@brenna, kind]), "valley_inn", ["brenna", "ada"]) == "ada"
  end

  test "with no person of a fitting occupation, the room answers as a group" do
    rows = inn([@marit, @wil])
    assert listener(rows) == {:room, nil}

    assert {:said, [%{"listener" => nil, "words" => "Is the stew hot?"}], reply} =
             Say.run(rows, "me", command(rows, "Is the stew hot?"))

    assert reply == "You say to the room: \"Is the stew hot?\""
  end

  test "a place with no keeper has no answerer" do
    rows = inn([@brenna, @wil])
    assert Listener.answerer(rows, "market_square", ["brenna", "wil"]) == nil
  end

  test "with nobody here, the words are refused in plain words" do
    assert listener(inn([])) == {:refused, "nobody here hears you"}
  end

  test "the eval line names the person who answers the room, or is /say for a group" do
    assert Chronicle.Offline.line(inn([@marit, @brenna]), "me", "'evening") ==
             "/say to brenna holt"

    assert Chronicle.Offline.line(inn([@marit, @wil]), "me", "'evening") == "/say"
  end

  defp command(rows, words) do
    {:ok, %Command{} = command} = Commands.parse({rows, "me"}, "/say " <> words)
    command
  end
end
