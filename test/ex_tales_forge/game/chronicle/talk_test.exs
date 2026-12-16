defmodule TalesForge.Game.Chronicle.TalkTest do
  # Spike #915: Jev reads player and NPC lines, the LLM narrates facts.
  # The adapter is TalesForge.Game.Chronicle.TalkStub: no model call.
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Instance
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Sessions

  @world [
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item"},
    %{"fact" => "thing", "id" => "stew", "name" => "stew", "kind" => "item"},
    %{"fact" => "thing", "id" => "rope", "name" => "rope", "kind" => "item"},
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
    %{"fact" => "at", "thing" => "axe", "place" => "ground", "in" => "inn"},
    %{"fact" => "at", "thing" => "stew", "place" => "brenna"},
    %{"fact" => "at", "thing" => "rope", "place" => "ground", "in" => "cellar"},
    %{"fact" => "purse", "who" => "gavin", "copper" => 10},
    %{"fact" => "purse", "who" => "brenna", "copper" => 20},
    %{"fact" => "price", "seller" => "brenna", "item" => "stew", "copper" => 5},
    %{"fact" => "served", "seller" => "brenna", "item" => "stew"}
  ]

  @buy_text "I'll take a bowl of stew from Brenna"
  @offer_line "A bowl of stew, love? Five copper, hot from the pot."
  @wrong_line "Fresh rope for you, two copper!"
  @fixed_line "Ah, forgive me, I have no rope. Only stew today."

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Talk spike"})
    TalesForge.DataCase.clear_chronicle!(session.id)
    Instance.chronicle(session.id, {:seed, @world})
    Application.put_env(:ex_tales_forge, :chronicle_talk_pid, self())

    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
      @buy_text => "/buy stew from brenna",
      @offer_line => "/offer stew",
      @wrong_line => "/offer rope"
    })

    on_exit(fn ->
      for key <- [:chronicle_talk_pid, :chronicle_talk_reads, :chronicle_talk_lines],
          do: Application.delete_env(:ex_tales_forge, key)

      if pid = Instance.whereis(session.id), do: GenServer.stop(pid)
    end)

    %{id: session.id}
  end

  defp rows(id), do: Instance.chronicle(id, :chronicle)

  defp state(id),
    do: {Chronicle.inventory(rows(id), "brenna"), purses(id), Chronicle.tick(rows(id))}

  defp purses(id), do: {Chronicle.purse(rows(id), "gavin"), Chronicle.purse(rows(id), "brenna")}
  defp lines(lines), do: Application.put_env(:ex_tales_forge, :chronicle_talk_lines, lines)

  test "a free-text buy becomes /buy stew from brenna, booked as facts the narration gets",
       %{id: id} do
    said = Talk.player(id, "gavin", @buy_text)

    assert_received {:jev_read, @buy_text, commands}
    assert TalesForge.ChronicleMenu.line?(commands, "/buy stew from brenna")
    assert said.command == "/buy stew from brenna"
    assert {:ok, _} = said.outcome

    assert Enum.map(said.facts, & &1.payload) == [
             %{"fact" => "at", "thing" => "stew", "place" => "brenna", "quantity" => 0},
             %{"fact" => "at", "thing" => "stew", "place" => "gone", "quantity" => 1},
             %{"fact" => "purse", "who" => "gavin", "copper" => 5},
             %{"fact" => "purse", "who" => "brenna", "copper" => 25}
           ]

    assert said.facts == Enum.take(rows(id), -4)
    assert said.narration.facts == said.facts
    assert said.narration.perceives == %{items: ["axe"], people: ["Brenna"]}
    assert_received {:llm_speak, _narrator, user}
    assert user =~ ~s("place":"gone")
    assert user =~ ~s("copper":25)
    assert said.prose == "The stub narrates."
    assert purses(id) == {5, 25}
  end

  test "Jev picks /say to brenna and the code adds the player's own words, unchanged", %{id: id} do
    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
      "Good evening, mam" => "/say to brenna"
    })

    said = Talk.player(id, "gavin", "Good evening, mam")

    assert_received {:jev_read, "Good evening, mam", commands}
    assert TalesForge.ChronicleMenu.line?(commands, "/say to brenna")
    assert said.command == "/say Good evening, mam to brenna"
    assert {:said, _reply} = said.outcome
    assert said.prose == nil

    assert [%{"speaker" => "gavin", "listener" => "brenna", "words" => "Good evening, mam"}] =
             for(%{payload: %{"fact" => "said"} = fact} <- rows(id), do: fact)
  end

  test "slash input goes straight to the engine, with no Jev read", %{id: id} do
    said = Talk.player(id, "gavin", "/pick up axe")

    refute_received {:jev_read, _, _}
    assert said.command == "/pick up axe"
    assert Chronicle.inventory(rows(id), "gavin") == [%{id: "axe", name: "axe", quantity: 1}]
  end

  test "text that Jev reads as no command is speech: the engine gets nothing", %{id: id} do
    before = rows(id)
    said = Talk.player(id, "gavin", "Good evening, Brenna.")

    assert %{command: nil, outcome: :speech, facts: [], prose: nil} = said
    assert rows(id) == before
  end

  test "Brenna's prompt holds her real stock and prices", %{id: id} do
    lines([@offer_line])
    Talk.Npc.offer({id, Chronicle.load(id)}, "brenna", "gavin")

    assert_received {:llm_speak, system, user}
    assert system =~ "- stew: 5 copper"
    refute system =~ "rope"
    assert user =~ "Gavin"
    assert_received {:talk_opts, [session_id: ^id]}
  end

  test "Jev reads Brenna's line into a typed offer and the engine accepts it", %{id: id} do
    lines([@offer_line])
    said = Talk.Npc.offer({id, Chronicle.load(id)}, "brenna", "gavin")

    assert_received {:jev_read, @offer_line, commands}
    assert TalesForge.ChronicleMenu.line?(commands, "/offer stew")
    assert said.line == @offer_line
    assert said.command == "/offer stew"
    assert {:ok, "Brenna offers the stew for 5 copper."} = said.outcome

    assert [%{"fact" => "offer", "seller" => "brenna", "item" => "stew", "copper" => 5}] =
             Enum.map(said.facts, & &1.payload)

    assert Chronicle.inventory(rows(id), "brenna") == [%{id: "stew", name: "stew", quantity: 1}]
    assert purses(id) == {10, 20}
  end

  test "an offer of stock Brenna does not have is refused; she corrects herself and nothing moves",
       %{id: id} do
    before = state(id)
    lines([@wrong_line, @fixed_line])
    said = Talk.Npc.offer({id, Chronicle.load(id)}, "brenna", "gavin")

    assert_received {:llm_speak, _system, _first}
    assert_received {:llm_speak, _system, second}
    assert second =~ "Brenna has no rope"
    assert said.line == @fixed_line
    assert said.outcome == :speech
    assert state(id) == before

    assert [%{"actor" => "brenna", "reason" => "Brenna has no rope"}] =
             for(%{kind: "chronicle.refusal"} = row <- said.facts, do: row.payload)

    assert refusals(id) == []
  end

  test "when every line offers stock she does not have, she says nothing and nothing moves",
       %{id: id} do
    before = state(id)
    lines([@wrong_line])
    said = Talk.Npc.offer({id, Chronicle.load(id)}, "brenna", "gavin")

    assert %{line: nil, outcome: {:refused, _}} = said
    assert state(id) == before
    assert length(for(%{kind: "chronicle.refusal"} <- said.facts, do: 1)) == 2
    assert refusals(id) == []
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
  defp refusals(id), do: for(%{kind: "chronicle.refusal"} = row <- rows(id), do: row.payload)
end
