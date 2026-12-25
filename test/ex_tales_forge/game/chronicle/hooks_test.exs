defmodule TalesForge.Game.Chronicle.HooksTest do
  @moduledoc """
  Hooks told only once, as chronicle facts and NPC moves (#899, decision 0032).
  Jev and the LLM are stubbed (`TalesForge.Game.Chronicle.TalkStub`).
  """
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AI.Prompt.Files
  alias TalesForge.Game
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Layers
  alias TalesForge.Game.Chronicle.Start
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State

  @osric "Osric Vane, the Guild steward in the Market Square"
  @pitch ~s(Brenna grins. "Osric Vane up in the Market Square buys village shares in the mine and pays good coin to hire steel.")

  setup do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    {:ok, session} = Sessions.create_session(%{name: "Hooks", adventure_id: "tin_valley"})
    id = session.id
    _ = Chronicle.run(id, :start)

    Application.put_env(:ex_tales_forge, :chronicle_talk_pid, self())

    on_exit(fn ->
      for key <- [:chronicle_talk_pid, :chronicle_talk_reads, :chronicle_talk_lines],
          do: Application.delete_env(:ex_tales_forge, key)
    end)

    %{id: id, me: Cast.player(id), brenna: Session.id(id, "innkeep")}
  end

  defp rows(id), do: Chronicle.load(id)

  defp offered(id), do: Hooks.offered(rows(id))

  defp refusals(id), do: for(%{kind: "chronicle.refusal"} = r <- rows(id), do: r.payload)

  defp offer_moves(id, npc, character) do
    rows(id) |> Allowed.allowed(npc, character) |> Layers.Hooks.offerable()
  end

  defp gm_prompt(test_pid, narrative) do
    stub_llm(fn
      :gm, user, _system ->
        send(test_pid, {:gm_prompt, user})
        %{"narrative" => narrative}

      :character_voice, user, _system ->
        send(test_pid, {:character_voice_prompt, user})
        %{"narrative" => narrative}

      _kind, _user, _system ->
        :default
    end)
  end

  # The GM prompt block of the person that the character asked (#1029).
  defp asked_block(prompt) do
    [_, people] = String.split(prompt, "## Present people (as the character sees them)", parts: 2)
    [json | _] = String.split(people, "\n\n", parts: 2)

    json
    |> Jason.decode!()
    |> Enum.find(&Map.has_key?(&1, "asked"))
  end

  # Words to Brenna: she answers through the NPC Actor call (decision 0068).
  defp say(id, words), do: Sessions.submit_message(id, "/say #{words} to brenna")

  describe "hooks as chronicle facts" do
    test "the tin_valley start books a hook fact for osric_shares and a knows_hook fact for Brenna",
         %{id: id, brenna: brenna} do
      hooks = Facts.facts(rows(id), "hook")
      assert Enum.count(hooks, &(&1["id"] == "osric_shares")) == 1

      assert %{"text" => @osric <> _, "names" => ["Osric"]} =
               Enum.find(hooks, &(&1["id"] == "osric_shares"))

      assert %{"npc" => ^brenna, "hook" => "osric_shares"} =
               Enum.find(Facts.facts(rows(id), "knows_hook"), &(&1["hook"] == "osric_shares"))

      assert "osric_shares" in Hooks.known(rows(id), brenna)
    end
  end

  describe "offer_lead as an allowed move" do
    test "allowed for Brenna before hook.offered for this character, not after; still for a second character",
         %{id: id, me: me, brenna: brenna} do
      assert "osric_shares" in offer_moves(id, brenna, me)

      Chronicle.run(id, {:offer_lead, brenna, me, "osric_shares"})

      assert [%{"character" => ^me, "hook" => "osric_shares", "npc" => ^brenna}] = offered(id)
      refute "osric_shares" in offer_moves(id, brenna, me)
      assert "caldern_shaft" in offer_moves(id, brenna, me)

      second = Ecto.UUID.generate()
      assert "osric_shares" in offer_moves(id, brenna, second)
    end

    test "a second offer of the same hook to the same character is refused",
         %{id: id, me: me, brenna: brenna} do
      assert {:ok, _} = Chronicle.run(id, {:offer_lead, brenna, me, "osric_shares"})
      assert {:refused, _} = Chronicle.run(id, {:offer_lead, brenna, me, "osric_shares"})
      assert length(offered(id)) == 1
    end
  end

  describe "layer merge" do
    defp cmd(verb, targets \\ []), do: %{verb: verb, targets: targets}

    test "add, replace and remove modes apply in priority order" do
      assert Layers.merge([
               %{mode: :add, commands: [cmd("/look"), cmd("/buy", ["stew from brenna"])]},
               %{mode: :add, commands: [cmd("/buy", ["ale from brenna"]), cmd("/drop", ["axe"])]}
             ]) == [
               cmd("/look"),
               cmd("/buy", ["stew from brenna", "ale from brenna"]),
               cmd("/drop", ["axe"])
             ]

      assert Layers.merge([
               %{mode: :add, commands: [cmd("/look"), cmd("/drop", ["axe"])]},
               %{mode: :replace, commands: [cmd("/leads")]},
               %{mode: :add, commands: [cmd("/look")]}
             ]) == [cmd("/leads"), cmd("/look")]

      assert Layers.merge([
               %{mode: :add, commands: [cmd("offer_lead", ["a", "b"]), cmd("/look")]},
               %{mode: :remove, commands: [cmd("offer_lead", ["a"])]},
               %{mode: :remove, commands: [cmd("/look")]}
             ]) == [cmd("offer_lead", ["b"])]
    end

    test "a remove layer from a hook.offered fact drops offer_lead for that character only",
         %{id: id, me: me, brenna: brenna} do
      Chronicle.seed(id, rows(id), [
        %{"fact" => "hook.offered", "character" => me, "hook" => "osric_shares", "npc" => brenna}
      ])

      targets = fn character ->
        Allowed.allowed(rows(id), brenna, character)
        |> Enum.find(%{targets: []}, &(&1.verb == "offer_lead"))
        |> Map.fetch!(:targets)
      end

      refute "osric_shares" in targets.(me)
      assert "osric_shares" in targets.(Ecto.UUID.generate())
    end

    test "the same merge gives a player and an NPC their commands with no controller check",
         %{id: id, me: me, brenna: brenna} do
      player = Allowed.allowed(rows(id), me, me)
      npc = Allowed.allowed(rows(id), brenna, me)

      assert %{verb: "/look", targets: []} in player and %{verb: "/leads", targets: []} in player
      assert %{verb: "/look", targets: []} in npc and %{verb: "/leads", targets: []} in npc
      assert Enum.find(npc, &(&1.verb == "offer_lead")).targets |> Enum.member?("osric_shares")
      refute Enum.any?(player, &(&1.verb == "offer_lead"))

      refute Enum.any?(player, &(&1.verb == "/ask"))

      Chronicle.seed(id, rows(id), [%{"fact" => "knows", "who" => me, "person" => brenna}])
      known_player = Allowed.allowed(rows(id), me, me)

      assert Enum.any?(
               known_player,
               &(&1.verb == "/ask" and "brenna holt about osric shares" in &1.targets)
             )

      player = known_player

      # Slash autocomplete reads the merged result.
      assert Game.slash_commands(id, me) == player
      refute File.read!("lib/ex_tales_forge/game/chronicle/allowed.ex") =~ "controller"
      refute File.read!("lib/ex_tales_forge/game/chronicle/layers.ex") =~ "controller"
    end
  end

  describe "turns" do
    test "Jev reads a Brenna line that offers the Osric lead, the turn books hook.offered, and her next prompt has no Osric hook text",
         %{id: id, me: me, brenna: brenna} do
      gm_prompt(self(), @pitch)

      Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
        @pitch => "offer_lead osric_shares"
      })

      assert {:ok, _} = say(id, "Any work around here?")
      assert_received {:character_voice_prompt, first}
      assert first =~ @osric
      assert_received {:jev_read, @pitch, commands}
      assert TalesForge.ChronicleMenu.line?(rows(id), brenna, commands, "offer_lead osric_shares")

      assert [%{"character" => ^me, "hook" => "osric_shares", "npc" => ^brenna}] = offered(id)
      refute "osric_shares" in offer_moves(id, brenna, me)

      assert {:ok, _} = say(id, "Tell me more.")
      assert_received {:character_voice_prompt, second}
      refute second =~ @osric
      assert second =~ "Caldern Voss"
    end

    test "/ask brenna about osric after it was offered puts the hook text in that turn's context and books no new fact",
         %{id: id, me: me, brenna: brenna} do
      Chronicle.run(id, {:offer_lead, brenna, me, "osric_shares"})
      gm_prompt(self(), "Brenna nods.")

      non_memory = fn list ->
        Enum.reject(list, &match?(%{payload: %{"fact" => "memory"}}, &1))
      end

      facts_before = length(non_memory.(rows(id)))

      assert {:ok, %{status: :processing}} =
               Sessions.submit_message(id, "/ask brenna about osric")

      # Brenna answers through the NPC Actor call (decision 0068).
      assert_received {:character_voice_prompt, prompt}
      assert prompt =~ "asks you about this lead: " <> @osric
      assert length(offered(id)) == 1
      assert refusals(id) == []
      assert length(non_memory.(rows(id))) == facts_before

      # The hook text is there for that one turn only.
      assert {:ok, _} = say(id, "Thanks.")
      assert_received {:character_voice_prompt, next}
      refute next =~ @osric
    end

    test "free text that Jev reads as /ask plays the ask turn", %{id: id, me: me, brenna: brenna} do
      Chronicle.run(id, {:offer_lead, brenna, me, "osric_shares"})
      gm_prompt(self(), "Brenna nods.")

      Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
        "Brenna, what was that about Osric?" => "/ask brenna holt about osric_shares"
      })

      assert {:ok, %{status: :processing}} =
               Sessions.submit_message(id, "Brenna, what was that about Osric?")

      assert_received {:character_voice_prompt, prompt}
      assert prompt =~ "asks you about this lead: " <> @osric
      assert length(offered(id)) == 1
    end

    test "when every Brenna hook was offered, no pack hook text stays in the prompt, Osric included",
         %{id: id, me: me, brenna: brenna} do
      gm_prompt(self(), "Brenna wipes the bar.")

      texts =
        for %{id: hook, text: text} <- Hooks.hooks(rows(id)),
            hook in Hooks.known(rows(id), brenna),
            do: text

      assert Enum.any?(texts, &(&1 =~ "Osric Vane"))

      for hook <- Hooks.known(rows(id), brenna),
          do: assert({:ok, _} = Chronicle.run(id, {:offer_lead, brenna, me, hook}))

      assert {:ok, _} = say(id, "Anything else?")
      assert_received {:character_voice_prompt, prompt}

      refute prompt =~ ~s("hooks")
      for text <- texts, do: refute(prompt =~ text)
      refute prompt =~ "Osric Vane"
    end

    test "asking an NPC who does not know the hook books a refusal", %{id: id} do
      gm_prompt(self(), "Brenna shrugs.")

      [%{id: other} | _] =
        Enum.reject(
          Hooks.hooks(rows(id)),
          &(&1.id in Hooks.known(rows(id), Session.id(id, "innkeep")))
        )

      assert {:ok, %{status: :processing}} =
               Sessions.submit_message(id, "/ask brenna about #{other}")

      assert_received {:gm_prompt, prompt}
      assert [%{"input" => "/ask brenna about " <> ^other}] = refusals(id)
      assert asked_block(prompt)["asked"] =~ "This person says so, briefly."
      assert offered(id) == []
    end
  end

  describe "GM moves (#950)" do
    test "in the Valley Inn the GM gets /go only to the exits; slash chips and Jev keep the far places",
         %{id: id, me: me, brenna: brenna} do
      rows = rows(id)
      inn = Facts.place(rows, me)
      assert Facts.place(rows, brenna) == inn

      %{views: views} =
        Hooks.View.for_turn(%State{session: Sessions.get_session!(id)}, nil)

      # The roster shows the GM only the NPCs present with the player.
      present =
        for npc <- Facts.people(rows),
            npc != me,
            Facts.place(rows, npc) == inn,
            do: Session.slug(id, npc)

      assert "innkeep" in present
      moves = Enum.flat_map(present, &views[&1].moves)

      for far <- ["/go orc nest", "/go mine workings"], do: refute(far in moves)

      for exit <- ["/go inn yard", "/go tin valley village"],
          do: assert(exit in moves)

      chips = for %{verb: "/go", targets: targets} <- Game.slash_commands(id, me), do: targets
      assert "mine workings" in List.flatten(chips)

      assert TalesForge.ChronicleMenu.line?(
               rows,
               me,
               Allowed.commands(rows, me),
               "/go mine workings"
             )
    end
  end

  describe "/leads" do
    test "/leads lists exactly the offered hooks, and appears in the allowed commands",
         %{id: id, me: me, brenna: brenna} do
      assert Enum.any?(Game.slash_commands(id, me), &(&1.verb == "/leads"))
      assert {:ok, "You have no leads yet."} = ChronicleTyped.run(id, me, "/leads")

      Chronicle.run(id, {:offer_lead, brenna, me, "osric_shares"})
      Chronicle.run(id, {:offer_lead, brenna, me, "caldern_shaft"})

      assert {:ok, reply} = ChronicleTyped.run(id, me, "/leads")
      texts = Enum.map(Hooks.leads(rows(id), me), & &1.text)
      assert length(texts) == 2
      assert reply == "Your leads: " <> Enum.map_join(texts, " ", &"- #{&1}")
      assert reply =~ @osric
      assert reply =~ "Caldern Voss"
      refute reply =~ "busy nights"
    end
  end

  describe "the push" do
    test "the task rule and the Osric Situation line are gone; the inn door line remains",
         %{id: id} do
      gm = Files.gm_system()
      refute gm =~ "By the end of the player's second turn"
      refute gm =~ "without waiting to be asked"

      session = Sessions.get_session!(id)

      assert session.world_state["situation_lines"] == [
               "It is the evening of your fourth day on the road. You have just come in from the cold behind Elin Harrow, with Ness Corrow and Aldo of Brennick."
             ]
    end
  end

  describe "trade facts" do
    test "trade_facts has no controller branch; a character with buys/serves in its definition gets those facts whoever controls it" do
      refute File.read!("lib/ex_tales_forge/game/chronicle/start.ex") =~ "controller"

      definition = %{
        "stock" => [
          %{"id" => "stew_bowl", "name" => "stew", "quantity" => 2, "price_copper" => 5}
        ],
        "buys" => ["axe"],
        "serves" => ["stew_bowl"]
      }

      for _controller <- ["gm", "player"] do
        facts =
          Start.facts_of(%{id: "c1", name: "C", location_id: "inn", definition: definition})

        assert %{"fact" => "buys", "buyer" => "c1", "items" => ["axe"]} in facts
        assert %{"fact" => "served", "seller" => "c1", "item" => "stew_bowl"} in facts
      end
    end
  end
end
