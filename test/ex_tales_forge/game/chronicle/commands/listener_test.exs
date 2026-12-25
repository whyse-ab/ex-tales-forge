defmodule TalesForge.Game.Chronicle.Commands.ListenerTest do
  @moduledoc "#1010, #1015 (decisions 0061, 0062): who answers a `/say` with no person named. Pure."
  use ExUnit.Case, async: true

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Commands.Epithet
  alias TalesForge.Game.Chronicle.Commands.Listener
  alias TalesForge.Game.Chronicle.Commands.Responder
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

    assert Responder.keeper(inn([shy, @brenna]), "valley_inn", ["tam", "brenna"]) == "brenna"
    assert Responder.keeper(inn([@brenna, kind]), "valley_inn", ["brenna", "ada"]) == "ada"
  end

  # #1015: the person who spoke to me most recently answers the room first.
  defp said(rows, speaker, listener),
    do:
      Chronicle.rows(
        Enum.map(rows, & &1.payload) ++
          [%{"fact" => "said", "speaker" => speaker, "listener" => listener, "words" => "Hi"}]
      )

  test "the person who spoke to me most recently answers the room, before the keeper" do
    rows = inn([@marit, @wil, @brenna])
    assert listener(said(rows, "wil", "me")) == {:room, "wil"}
    assert listener(rows |> said("wil", "me") |> said("me", "marit")) == {:room, "marit"}
  end

  test "a person who spoke to me but has left does not answer the room" do
    rows = inn([@marit, @wil, @brenna]) |> said("gone", "me")
    assert listener(rows) == {:room, "brenna"}
  end

  test "with nobody who spoke to me and no keeper, nobody answers and the words fall flat" do
    rows = inn([@marit, @wil])
    assert listener(rows) == {:room, nil}

    assert {:said, [%{"listener" => nil, "words" => "Is the stew hot?"}], reply} =
             Say.run(rows, "me", command(rows, "Is the stew hot?"))

    assert reply == "You say to the room: \"Is the stew hot?\""
  end

  test "a place with no keeper has no keeper to answer" do
    rows = inn([@brenna, @wil])
    assert Responder.keeper(rows, "market_square", ["brenna", "wil"]) == nil
  end

  test "with nobody here, the words are refused in plain words" do
    assert listener(inn([])) == {:refused, "nobody here hears you"}
  end

  test "the eval line names the person who answers the room, or is /say when nobody answers" do
    assert Chronicle.Offline.line(inn([@marit, @brenna]), "me", "'evening") ==
             "/say to brenna holt"

    assert Chronicle.Offline.line(inn([@marit, @wil]), "me", "'evening") == "/say"
  end

  defp command(rows, words) do
    {:ok, %Command{} = command} = Commands.parse({rows, "me"}, "/say " <> words)
    command
  end

  # #1144: a role or an epithet in the words picks the character it names.
  @guild {"tomas", "Tomas Vell",
          %{"occupation" => "guild_steward", "extraversion" => 6, "agreeableness" => 5}}

  test "#983: \"Not you, Tomas. Goodwife, ...\" goes to the innkeeper, not the recent speaker" do
    rows = inn([@guild, @marit, @brenna]) |> said("tomas", "me")
    words = "\"Not you, Tomas. Goodwife, what is your name and what do you serve here?\""
    assert listener(rows, words) == {:room, "brenna"}
  end

  test "#1144: \"Innkeeper, ...\" goes to the innkeeper, not the recent speaker" do
    rows = inn([@marit, @wil, @brenna]) |> said("me", "marit")

    words =
      ~s(I turn to the innkeeper at the bar. "Innkeeper, what is your name? ) <>
        ~s(And have you heard anything about trouble at the mine?")

    assert listener(rows, words) == {:room, "brenna"}
  end

  test "with more characters of the named occupation, the higher extraversion answers" do
    other = {"ola", "Ola Brand", %{"occupation" => "miner", "extraversion" => 9}}
    rows = inn([@marit, other, @brenna]) |> said("me", "brenna")
    assert Epithet.addressed(rows, ["marit", "ola", "brenna"], "Miner, a word?") == "ola"
    assert listener(rows, "Miner, a word?") == {:room, "ola"}
  end

  test "an epithet with nobody of that occupation here falls back to the recent speaker" do
    rows = inn([@marit, @wil, @brenna]) |> said("wil", "me")
    assert listener(rows, "Smith, is the forge hot?") == {:room, "wil"}
  end

  test "unaddressed words go to the recent speaker, then the keeper, then nobody" do
    rows = inn([@marit, @wil, @brenna])
    assert listener(said(rows, "marit", "me"), "Fine weather") == {:room, "marit"}
    assert listener(rows, "Fine weather") == {:room, "brenna"}
    assert Responder.of(rows, "me", ["marit", "wil"]) == nil
  end

  # #1267: a present character's own name in the words addresses that character.
  test "#1267: a name in the words beats the recent speaker and the keeper" do
    rows = inn([@marit, @wil, @brenna]) |> said("wil", "me")
    assert listener(rows, "Marit Harrow? Is the road safe?") == {:room, "marit"}
    assert listener(rows, "Marit, is the road safe?") == {:room, "marit"}
  end

  test "#1267: a name beats the keeper" do
    rows = inn([@marit, @wil, @brenna])
    assert listener(rows, "Wil Carrow, is the road safe?") == {:room, "wil"}
  end

  test "#1267: a role or an epithet in the words comes before a name" do
    rows = inn([@guild, @marit, @brenna])
    words = ~s("Not you, Tomas. Goodwife, what is your name?")
    assert listener(rows, words) == {:room, "brenna"}
  end

  test "#1267: when two present characters share the named name, today's rules stay" do
    hilde = {"hilde", "Hilde Brask", %{"occupation" => "smith"}}
    other = {"hilde_two", "Hilde Fenn", %{"occupation" => "widow"}}
    rows = inn([hilde, other, @brenna])
    assert listener(rows, "Hilde, is the road safe?") == {:room, "brenna"}
    assert listener(rows, "Hilde Brask, is the road safe?") == {:room, "hilde"}
  end

  test "#1267: a name inside a longer word does not address the character" do
    rows = inn([@marit, @wil, @brenna])
    assert listener(rows, "Is Maritown far?") == {:room, "brenna"}
  end
end
