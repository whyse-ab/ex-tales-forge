defmodule TalesForge.Game.Chronicle.TalkTest do
  # Spike #915: Jev reads player lines, the LLM narrates facts. A seller's
  # offer comes from the engine (#989), not from an NPC line.
  # The adapter is TalesForge.Game.Chronicle.TalkStub: no model call.
  use TalesForge.DataCase, async: true

  alias TalesForge.Game.Instance
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Start
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Chronicle.TalkStub

  @world [
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{
      "fact" => "thing",
      "id" => "brenna",
      "name" => "Brenna",
      "kind" => "person",
      "appearance" => "a woman with flour on her sleeves"
    },
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item", "copper_value" => 3},
    %{"fact" => "thing", "id" => "stew", "name" => "stew", "kind" => "item"},
    %{"fact" => "thing", "id" => "rope", "name" => "rope", "kind" => "item"},
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
    %{"fact" => "at", "thing" => "axe", "place" => "inn"},
    %{"fact" => "thing", "id" => "bar_counter", "name" => "bar counter", "kind" => "container"},
    %{"fact" => "at", "thing" => "bar_counter", "place" => "inn"},
    %{"fact" => "stock_in", "seller" => "brenna", "container" => "bar_counter"},
    %{"fact" => "at", "thing" => "stew", "place" => "bar_counter"},
    %{"fact" => "at", "thing" => "rope", "place" => "cellar"},
    %{"fact" => "purse", "who" => "gavin", "copper" => 10},
    %{"fact" => "purse", "who" => "brenna", "copper" => 20},
    %{"fact" => "price", "seller" => "brenna", "item" => "stew", "copper" => 5},
    %{"fact" => "served", "seller" => "brenna", "item" => "stew"}
  ]

  @buy_text "I'll take a bowl of stew from Brenna"

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Talk spike"})
    TalesForge.DataCase.clear_chronicle!(session.id)
    Instance.chronicle(session.id, {:seed, @world})
    TalkStub.put(:pid, self())

    TalkStub.put(:reads, %{
      @buy_text => "/buy stew from brenna"
    })

    on_exit(fn ->
      if pid = Instance.whereis(session.id), do: GenServer.stop(pid)
    end)

    %{id: session.id}
  end

  defp rows(id), do: Instance.chronicle(id, :chronicle)

  defp purses(id), do: {Chronicle.purse(rows(id), "gavin"), Chronicle.purse(rows(id), "brenna")}
  defp lines(lines), do: TalkStub.put(:lines, lines)

  test "a free-text buy becomes /buy stew from brenna, booked as facts the narration gets",
       %{id: id} do
    said = Talk.player(id, "gavin", @buy_text)

    assert_received {:jev_read, @buy_text, commands}
    assert TalesForge.ChronicleMenu.line?(rows(id), "gavin", commands, "/buy stew from brenna")
    assert %Command{verb: :buy, what: {:all, "stew"}, who: "brenna"} = said.command
    assert {:ok, _} = said.outcome

    assert Enum.map(said.facts, & &1.payload) == [
             %{"fact" => "at", "thing" => "stew", "place" => "bar_counter", "quantity" => 0},
             %{"fact" => "at", "thing" => "stew", "place" => "gavin", "quantity" => 1},
             %{"fact" => "purse", "who" => "gavin", "copper" => 5},
             %{"fact" => "purse", "who" => "brenna", "copper" => 25}
           ]

    assert said.facts == Enum.take(rows(id), -4)
    assert said.narration.facts == said.facts

    assert said.narration.perceives == %{
             items: ["axe", "bar counter"],
             people: ["a woman with flour on her sleeves"]
           }

    assert_received {:llm_speak, _narrator, user}
    assert user =~ "The character sees people, one per line:\n- a woman with flour on her sleeves"
    assert user =~ ~s("place":"gavin")
    assert user =~ ~s("copper":25)
    assert said.prose == "The stub narrates."
    assert purses(id) == {5, 25}
  end

  test "/look gives the narrator the glance with no contents or counts, and asks for a survey",
       %{id: id} do
    said = Talk.player(id, "gavin", "/look")

    assert said.narration.perceives == %{
             items: ["bar counter", "axe"],
             people: ["a woman with flour on her sleeves"]
           }

    assert_received {:llm_speak, narrator, user}
    assert narrator =~ "When the character looks around, survey the scene"
    refute user =~ "stew"
    refute user =~ ~r/\d/
  end

  test "after a knows fact, the narrator gets the person by name (#1023)", %{id: id} do
    Instance.chronicle(
      id,
      {:seed, [%{"fact" => "knows", "who" => "gavin", "person" => "brenna"}]}
    )

    said = Talk.player(id, "gavin", @buy_text)

    assert said.narration.perceives.people == ["a woman with flour on her sleeves (Brenna)"]
    assert_received {:llm_speak, _narrator, user}
    assert user =~ "- a woman with flour on her sleeves (Brenna)"
  end

  test "the start books the NPC role, and the narrator gets a stranger with no role (#1031)",
       %{id: id} do
    marit = %{id: "marit", name: "Marit", location_id: "inn", definition: %{"role" => "innkeep"}}
    [thing | _facts] = Start.facts_of(marit)
    assert thing["role"] == "innkeep"

    Instance.chronicle(
      id,
      {:seed,
       [Map.put(thing, "appearance", "a grey-haired woman")] ++
         [%{"fact" => "at", "thing" => "marit", "place" => "inn"}]}
    )

    # `/look`, because `/skills` calls no narrator (#1055).
    said = Talk.player(id, "gavin", "/look")

    assert "a grey-haired woman" in said.narration.perceives.people
    assert_received {:llm_speak, _narrator, user}
    refute user =~ "the innkeep"
  end

  test "an ale purchase lists each present person on one line with their own appearance, and names the known seller (#1030)",
       %{id: id} do
    people = [
      %{
        "fact" => "thing",
        "id" => "lem",
        "name" => "Lem Drury",
        "kind" => "person",
        "appearance" => "a stocky man with a scar across his cheek"
      },
      %{
        "fact" => "thing",
        "id" => "marit",
        "name" => "Marit Harrow",
        "kind" => "person",
        "role" => "headwoman",
        "appearance" => "a woman in her fifties in a grey shawl"
      },
      %{"fact" => "at", "thing" => "lem", "place" => "inn"},
      %{"fact" => "at", "thing" => "marit", "place" => "inn"},
      %{"fact" => "knows", "who" => "gavin", "person" => "brenna"},
      %{"fact" => "knows", "who" => "gavin", "person" => "marit"},
      %{
        "fact" => "offer",
        "status" => "proposed",
        "proposed_by" => "brenna",
        "to" => "gavin",
        "exchange" => %{
          "holder_a" => "brenna",
          "holder_b" => "gavin",
          "out_a" => %{"items" => %{"stew" => 1}},
          "out_b" => %{"coins" => 5}
        },
        "open" => true
      }
    ]

    Instance.chronicle(id, {:seed, people})
    said = Talk.player(id, "gavin", "/accept")

    assert {:ok, _} = said.outcome

    assert said.narration.perceives.people == [
             "a woman with flour on her sleeves (Brenna)",
             "a stocky man with a scar across his cheek",
             "a woman in her fifties in a grey shawl (Marit Harrow, the headwoman)"
           ]

    assert_received {:llm_speak, narrator, user}
    assert narrator =~ "Keep each person's gender, seat and clothing as given."
    assert narrator =~ "Keep each trait with its own person."

    assert user =~
             "The character sees people, one per line:\n" <>
               "- a woman with flour on her sleeves (Brenna)\n" <>
               "- a stocky man with a scar across his cheek\n" <>
               "- a woman in her fifties in a grey shawl (Marit Harrow, the headwoman)\n"

    assert user =~ "The seller who serves the character: Brenna\n"
  end

  test "a buy from a seller the character does not know names no seller (#1030)", %{id: id} do
    said = Talk.player(id, "gavin", @buy_text)

    assert {:ok, _} = said.outcome
    assert said.narration.seller == nil
    assert_received {:llm_speak, _narrator, user}
    refute user =~ "seller who serves"
  end

  test "a buy from a known seller names the seller who serves (#1030)", %{id: id} do
    Instance.chronicle(
      id,
      {:seed, [%{"fact" => "knows", "who" => "gavin", "person" => "brenna"}]}
    )

    said = Talk.player(id, "gavin", @buy_text)

    assert {:ok, _} = said.outcome
    assert said.narration.seller == "Brenna"
    assert_received {:llm_speak, _narrator, user}
    assert user =~ "The seller who serves the character: Brenna\n"
  end

  test "an /accept from a seller the character does not know names no seller (#1030)", %{id: id} do
    Instance.chronicle(
      id,
      {:seed,
       [
         %{
           "fact" => "offer",
           "status" => "proposed",
           "proposed_by" => "brenna",
           "to" => "gavin",
           "exchange" => %{
             "holder_a" => "brenna",
             "holder_b" => "gavin",
             "out_a" => %{"items" => %{"stew" => 1}},
             "out_b" => %{"coins" => 5}
           },
           "open" => true
         }
       ]}
    )

    said = Talk.player(id, "gavin", "/accept")

    assert {:ok, _} = said.outcome
    assert said.narration.seller == nil
    assert_received {:llm_speak, _narrator, user}
    refute user =~ "seller who serves"
  end

  # Only a completed purchase names a seller who serves: on `/sell` the other
  # party is the buyer, and `/decline` and `/offer` complete no purchase.
  test "/sell to a known buyer names no seller who serves (#1030)", %{id: id} do
    Instance.chronicle(
      id,
      {:seed,
       [
         %{"fact" => "knows", "who" => "gavin", "person" => "brenna"},
         %{"fact" => "at", "thing" => "axe", "place" => "gavin"}
       ]}
    )

    said = Talk.player(id, "gavin", "/sell axe to brenna")

    assert {:ok, _} = said.outcome
    assert said.narration.seller == nil
    assert_received {:llm_speak, _narrator, user}
    refute user =~ "seller who serves"
  end

  test "/decline of a known seller's offer names no seller who serves (#1030)", %{id: id} do
    Instance.chronicle(
      id,
      {:seed,
       [
         %{"fact" => "knows", "who" => "gavin", "person" => "brenna"},
         %{
           "fact" => "offer",
           "status" => "proposed",
           "proposed_by" => "brenna",
           "to" => "gavin",
           "exchange" => %{
             "holder_a" => "brenna",
             "holder_b" => "gavin",
             "out_a" => %{"items" => %{"stew" => 1}},
             "out_b" => %{"coins" => 5}
           },
           "open" => true
         }
       ]}
    )

    said = Talk.player(id, "gavin", "/decline")

    assert {:ok, _} = said.outcome
    assert said.narration.seller == nil
    assert_received {:llm_speak, _narrator, user}
    refute user =~ "seller who serves"
  end

  test "/offer by the character names no seller who serves (#1030)", %{id: id} do
    Instance.chronicle(
      id,
      {:seed,
       [
         %{"fact" => "knows", "who" => "gavin", "person" => "brenna"},
         %{"fact" => "at", "thing" => "axe", "place" => "gavin_pack"},
         %{"fact" => "thing", "id" => "gavin_pack", "name" => "pack", "kind" => "container"},
         %{"fact" => "at", "thing" => "gavin_pack", "place" => "gavin"},
         %{"fact" => "stock_in", "seller" => "gavin", "container" => "gavin_pack"},
         %{"fact" => "price", "seller" => "gavin", "item" => "axe", "copper" => 3}
       ]}
    )

    said = Talk.player(id, "gavin", "/offer axe")

    assert {:ok, _} = said.outcome
    assert said.narration.seller == nil
    assert_received {:llm_speak, _narrator, user}
    refute user =~ "seller who serves"
  end

  test "Jev picks /say to brenna and the code adds the player's own words, unchanged", %{id: id} do
    TalkStub.put(:reads, %{
      "Good evening, mam" => "/say to brenna"
    })

    said = Talk.player(id, "gavin", "Good evening, mam")

    assert_received {:jev_read, "Good evening, mam", commands}
    assert TalesForge.ChronicleMenu.line?(rows(id), "gavin", commands, "/say to brenna")
    assert %Command{verb: :say, words: "Good evening, mam", who: "brenna"} = said.command
    assert {:said, _reply} = said.outcome
    assert said.prose == nil

    assert [%{"speaker" => "gavin", "listener" => "brenna", "words" => "Good evening, mam"}] =
             for(%{payload: %{"fact" => "said"} = fact} <- rows(id), do: fact)
  end

  test "slash input goes straight to the engine, with no Jev read", %{id: id} do
    said = Talk.player(id, "gavin", "/pick up axe")

    refute_received {:jev_read, _, _}
    assert %Command{verb: :pick_up, what: {:all, "axe"}} = said.command
    assert Chronicle.inventory(rows(id), "gavin") == [%{id: "axe", name: "axe", quantity: 1}]
  end

  test "text that Jev reads as no command is speech: the engine gets nothing", %{id: id} do
    before = rows(id)
    said = Talk.player(id, "gavin", "Good evening, Brenna.")

    assert %{command: nil, outcome: :speech, facts: [], prose: nil} = said
    assert rows(id) == before
  end

  test "the narration is never parsed: other narration text changes no fact", %{id: other} do
    {:ok, session} = Sessions.create_session(%{name: "Talk spike 2"})
    TalesForge.DataCase.clear_chronicle!(session.id)
    Instance.chronicle(session.id, {:seed, @world})
    on_exit(fn -> if pid = Instance.whereis(session.id), do: GenServer.stop(pid) end)

    lines(["You buy the stew. Brenna gives you 50 gold and a rope."])
    first = Talk.player(other, "gavin", @buy_text)
    lines(["Nothing happens. You still have 10 copper and the stew."])
    second = Talk.player(session.id, "gavin", @buy_text)

    assert first.prose != second.prose
    assert payloads(first.facts) == payloads(second.facts)
    assert payloads(rows(other)) == payloads(rows(session.id))

    assert Chronicle.inventory(rows(other), "gavin") ==
             Chronicle.inventory(rows(session.id), "gavin")

    assert purses(other) == purses(session.id)
  end

  defp payloads(rows), do: Enum.map(rows, &{&1.kind, &1.tick, &1.payload})
end
