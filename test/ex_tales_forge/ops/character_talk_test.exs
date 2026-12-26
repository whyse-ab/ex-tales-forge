defmodule TalesForge.Ops.CharacterTalkTest do
  @moduledoc """
  The character talk harness (#1218). The LLM caller is a stub, so no test
  calls the network.
  """
  # async: false - the stub records prompts in the test process, and the harness starts games of its own.
  use TalesForge.DataCase, async: false

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Ops.CharacterTalk

  @scene_file "priv/evals/scenes/aldo_confronted_privately.json"

  defp counts do
    %{
      games: Repo.aggregate(GameSession, :count),
      events: Repo.aggregate(SessionEvent, :count),
      turns: Repo.aggregate(Turn, :count),
      characters: Repo.aggregate(GameCharacter, :count)
    }
  end

  # A stub caller that records the user prompt of each call and replies.
  defp stub(reply \\ "Aldo says little.") do
    me = self()

    fn messages ->
      send(me, {:prompt, List.last(messages).content})
      {:ok, reply}
    end
  end

  defp prompts(acc \\ []) do
    receive do
      {:prompt, prompt} -> prompts([prompt | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  describe "scene setup" do
    test "the prompt has the place, witnesses, items, trust, player identity and turn 2 talk record" do
      scene = %{
        adventure: "tin_valley",
        character: "aldo_of_brennick",
        place: "valley_inn",
        trust: 3,
        items: ["wagon_pin", "water_gate_pin"],
        witnesses: ["innkeep"],
        known: true,
        player_name: "Maren Hald",
        player_sex: "female",
        turns: ["I found this wagon pin by the old tunnel.", "Where did you go at dusk?"]
      }

      assert {:ok, turns} = CharacterTalk.run_scene(scene, caller: stub())
      assert length(turns) == 2
      assert Enum.all?(turns, &(&1.reply == "Aldo says little."))

      [first, second] = prompts()

      assert first =~ "You are in Valley Inn."
      assert first =~ "rolled sleeves dusted with flour"
      refute first =~ "fighting braids"
      assert first =~ "On the ground: an oiled iron water-gate pin"
      assert first =~ "wagon pin wrapped in waxed cloth"
      assert first =~ "Trust toward speaker: 0.85"
      assert first =~ "The person speaking to you is Maren Hald, a woman (she/her)."
      assert first =~ "Maren Hald says to you: <<player_text>>I found this wagon pin"
      assert first =~ "You have said nothing to the character yet."
      refute first =~ "You replied:"

      assert second =~ "## Your recent talk with the character (already done)"
      assert second =~ "I found this wagon pin by the old tunnel."
      assert second =~ "You replied: Aldo says little."
      assert second =~ "Where did you go at dusk?"
    end

    test "without --known the character sees a stranger, and a male player is he/him" do
      scene = %{
        adventure: "tin_valley",
        character: "aldo_of_brennick",
        player_name: "Tom",
        player_sex: "male",
        turns: ["Hello."]
      }

      assert {:ok, _turns} = CharacterTalk.run_scene(scene, caller: stub())
      [prompt] = prompts()
      assert prompt =~ "a man (he/him)"
      refute prompt =~ "speaking to you is Tom"
    end

    test "dry run builds each prompt and calls no LLM" do
      scene = %{
        adventure: "tin_valley",
        character: "aldo_of_brennick",
        turns: ["Hello.", "Again."]
      }

      caller = fn _messages -> flunk("the dry run called the LLM") end

      assert {:ok, turns} =
               CharacterTalk.run_scene(scene,
                 caller: caller,
                 dry_run: true,
                 print: fn _ -> :ok end
               )

      assert Enum.map(turns, & &1.reply) == [nil, nil]
      assert List.last(turns).messages |> List.last() |> Map.get(:content) =~ "Again."
    end
  end

  describe "scripted scene file" do
    test "runs the starter scene and writes the Markdown text" do
      assert {:ok, scene} = CharacterTalk.read_scene(@scene_file)

      assert {:ok, turns} =
               CharacterTalk.run_file(@scene_file, caller: stub("Aldo looks away."))

      assert CharacterTalk.markdown(scene, turns) == """
             # Character talk: aldo_of_brennick

             - Adventure: tin_valley
             - Character: aldo_of_brennick
             - Place: valley_inn
             - Trust: 0
             - Items: wagon_pin, water_gate_pin
             - Player name: Maren Hald
             - Player sex: female
             - Known: the character knows the player's name

             ## Turn 1

             **Player:** Good evening, Aldo. I found these pins near the old mine tunnel, wrapped in waxed cloth and oiled. Do you know who left them there?

             **Reply:** Aldo looks away.

             **Trace:**

             ```text
             gut: fallback (INTENT_JEV off)
             move: pressure
             trust: 0.00 -> -0.15
             mood: calm -> tense
             posture: default -> confronted_privately_guarded
             pressure: 1 | strategy: deny
             witnesses: none (posture witness: no) | evidence: yes
             ```

             ## Turn 2

             **Player:** Old Rook saw a broad-shouldered man in a soldier's cloak walk toward the west road at dusk. Was that you?

             **Reply:** Aldo looks away.

             **Trace:**

             ```text
             gut: fallback (INTENT_JEV off)
             move: pressure
             trust: -0.15 -> -0.30
             mood: tense -> guarded
             posture: confronted_privately_guarded -> confronted_privately_guarded
             pressure: 2 | strategy: obfuscate
             witnesses: none (posture witness: no) | evidence: yes
             ```

             ## Turn 3

             **Player:** I only want the wagons to roll on time. Tell me the truth and I will keep it between us.

             **Reply:** Aldo looks away.

             **Trace:**

             ```text
             gut: fallback (INTENT_JEV off)
             move: pressure
             trust: -0.30 -> -0.45
             mood: guarded -> angry
             posture: confronted_privately_guarded -> confronted_privately_guarded
             pressure: 3 | strategy: threaten_quietly
             witnesses: none (posture witness: no) | evidence: yes
             ```
             """
    end
  end

  describe "interactive REPL" do
    test "plays lines until /quit and prints each reply" do
      {:ok, lines} = Agent.start_link(fn -> ["Hello.", "", "Who are you?", "/quit", "never"] end)

      read_line = fn ->
        Agent.get_and_update(lines, fn
          [h | t] -> {h, t}
          [] -> {:eof, []}
        end)
      end

      {:ok, out} = Agent.start_link(fn -> [] end)
      print = fn text -> Agent.update(out, &[text | &1]) end

      scene = %{adventure: "tin_valley", character: "aldo_of_brennick"}
      assert {:ok, turns} = CharacterTalk.repl(scene, read_line, caller: stub(), print: print)
      assert Enum.map(turns, & &1.player) == ["Hello.", "Who are you?"]

      printed = Agent.get(out, & &1) |> Enum.reverse()
      assert length(printed) == 4
      assert Enum.at(printed, 0) == "Aldo says little.\n"
      assert Enum.at(printed, 1) =~ "[trace]"
      assert Enum.at(printed, 1) =~ "trust: 0.00 -> 0.05"
      assert Enum.at(printed, 2) == "Aldo says little.\n"
      assert Enum.at(printed, 3) =~ "[trace]"
      assert Enum.at(printed, 3) =~ "trust: 0.05 -> 0.10"
    end
  end

  describe "cleanup" do
    test "deletes the temporary game after a run" do
      before = counts()
      scene = %{adventure: "tin_valley", character: "aldo_of_brennick", turns: ["Hello."]}
      assert {:ok, _} = CharacterTalk.run_scene(scene, caller: stub())
      assert counts() == before
    end

    test "deletes the temporary game when the caller raises" do
      before = counts()
      scene = %{adventure: "tin_valley", character: "aldo_of_brennick", turns: ["Hello."]}
      caller = fn _messages -> raise "caller failed" end

      assert_raise RuntimeError, "caller failed", fn ->
        CharacterTalk.run_scene(scene, caller: caller)
      end

      assert counts() == before
    end

    test "deletes the temporary game when the setup fails" do
      before = counts()
      scene = %{adventure: "tin_valley", character: "nobody", turns: ["Hello."]}

      assert {:error, "unknown character slug \"nobody\""} =
               CharacterTalk.run_scene(scene, caller: stub())

      assert counts() == before
    end
  end

  describe "errors" do
    test "unknown adventure" do
      assert {:error, "unknown adventure \"atlantis\""} =
               CharacterTalk.run_scene(%{adventure: "atlantis", character: "aldo_of_brennick"})
    end

    test "unknown character slug" do
      assert {:error, "unknown character slug \"dragon\""} =
               CharacterTalk.run_scene(%{adventure: "tin_valley", character: "dragon"})
    end

    test "unknown place and witness" do
      assert {:error, "unknown place \"moon\""} =
               CharacterTalk.run_scene(%{
                 adventure: "tin_valley",
                 character: "aldo_of_brennick",
                 place: "moon"
               })

      assert {:error, "unknown witness slug \"ghost\""} =
               CharacterTalk.run_scene(%{
                 adventure: "tin_valley",
                 character: "aldo_of_brennick",
                 witnesses: ["ghost"]
               })
    end

    test "missing scene file" do
      assert {:error, "missing scene file priv/evals/scenes/missing.json"} =
               CharacterTalk.run_file("priv/evals/scenes/missing.json")
    end
  end

  describe "turn trace and eval scenes (#1238)" do
    setup do
      endpoints = Application.get_env(:jev, :endpoints)
      mode = Application.get_env(:ex_tales_forge, :intent_jev)

      on_exit(fn ->
        Application.put_env(:jev, :endpoints, endpoints)

        if mode,
          do: Application.put_env(:ex_tales_forge, :intent_jev, mode),
          else: Application.delete_env(:ex_tales_forge, :intent_jev)
      end)

      :ok
    end

    defp with_jev_key do
      Application.put_env(:ex_tales_forge, :intent_jev, :on)

      Application.put_env(:jev, :endpoints,
        intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
      )
    end

    defp stub_jev_counted(reply) do
      me = self()

      Req.Test.stub(Jev.HTTP, fn conn ->
        send(me, :jev_call)
        reply.(conn)
      end)
    end

    defp count_msg(tag, acc \\ 0) do
      receive do
        ^tag -> count_msg(tag, acc + 1)
      after
        0 -> acc
      end
    end

    test "stubbed Jev tag prints tag, facts floor, before -> after values, and makes no extra calls" do
      with_jev_key()
      # :o5 is polite_inquiry; pins in the scene trigger the structured-facts floor.
      stub_jev_counted(&Jev.Test.respond(&1, gut: :o5))

      me = self()

      caller = fn _messages ->
        send(me, :llm_call)
        {:ok, "Aldo says nothing."}
      end

      scene = %{
        adventure: "tin_valley",
        character: "aldo_of_brennick",
        place: "valley_inn",
        trust: 0,
        items: ["wagon_pin", "water_gate_pin"],
        witnesses: ["marit_harrow"],
        known: true,
        turns: ["Good evening, Aldo.", "Wait, what about these pins?"]
      }

      assert {:ok, [t1, t2] = turns} = CharacterTalk.run_scene(scene, caller: caller)

      # Exact call counts: 1 Jev call and 1 LLM call per turn.
      assert count_msg(:jev_call) == 2
      assert count_msg(:llm_call) == 2

      md = CharacterTalk.markdown(scene, turns)
      assert md =~ "gut: polite_inquiry"
      assert md =~ "move: exposed (facts floor)"
      assert md =~ "witnesses: marit_harrow (posture witness: yes) | evidence: yes"

      # Before values on turn 2 match after values on turn 1.
      assert t2.mind_step.deltas.trust_before == t1.mind_step.deltas.trust
      assert t2.mind_step.deltas.mood_before == t1.mind_step.deltas.mood
      assert t2.mind_step.deltas.posture_before == t1.mind_step.deltas.posture_id
    end

    test "fallback reasons appear in trace for Jev off, not configured, timeout, 403 and none" do
      scene = %{
        adventure: "tin_valley",
        character: "aldo_of_brennick",
        place: "valley_inn",
        items: ["wagon_pin"],
        witnesses: [],
        turns: ["Are these yours?"]
      }

      # 1. INTENT_JEV off
      Application.put_env(:ex_tales_forge, :intent_jev, :off)
      {:ok, [t_off]} = CharacterTalk.run_scene(scene, caller: stub())
      assert CharacterTalk.trace(t_off.mind_step) =~ "gut: fallback (INTENT_JEV off)"
      assert CharacterTalk.trace(t_off.mind_step) =~ "move: pressure"

      # 2. Jev not configured
      Application.put_env(:ex_tales_forge, :intent_jev, :on)

      Application.put_env(:jev, :endpoints,
        intent: [base_url: "https://api.typesafe.ai", api_key: nil, model: "jev-1.13.0"]
      )

      {:ok, [t_nocfg]} = CharacterTalk.run_scene(scene, caller: stub())
      assert CharacterTalk.trace(t_nocfg.mind_step) =~ "gut: fallback (Jev not configured)"

      # 3. Timeout, 403, none
      with_jev_key()

      cases = [
        {&Req.Test.transport_error(&1, :timeout), "gut: fallback (timeout)"},
        {&Jev.Test.error(&1, 403, "forbidden"), "gut: fallback (error (HTTP 403))"},
        {&Jev.Test.respond(&1, gut: :none), "gut: fallback (none)"}
      ]

      for {reply, expected} <- cases do
        stub_jev_counted(reply)
        {:ok, [t]} = CharacterTalk.run_scene(scene, caller: stub())
        assert CharacterTalk.trace(t.mind_step) =~ expected
        assert CharacterTalk.trace(t.mind_step) =~ "move: pressure"
        assert count_msg(:jev_call) == 1
      end
    end

    test "dry run prints the trace and calls no LLM, and nil mind_step prints no mind step" do
      {:ok, out} = Agent.start_link(fn -> [] end)
      print = fn text -> Agent.update(out, &[text | &1]) end
      caller = fn _messages -> flunk("the dry run called the LLM") end

      scene = %{
        adventure: "tin_valley",
        character: "aldo_of_brennick",
        turns: ["Good evening, Aldo."]
      }

      assert {:ok, [turn]} =
               CharacterTalk.run_scene(scene, caller: caller, dry_run: true, print: print)

      printed = Agent.get(out, & &1) |> Enum.reverse() |> Enum.join()
      assert printed =~ "[trace]"
      assert printed =~ "trust: 0.00 -> 0.05"
      assert turn.reply == nil

      assert CharacterTalk.trace(nil) == "no mind step"

      assert CharacterTalk.markdown(scene, [%{player: "Hello", reply: "Hi", mind_step: nil}]) =~
               "**Trace:** no mind step"
    end

    test "every scene file in priv/evals/scenes/ loads and runs under dry_run without error" do
      files = Path.wildcard("priv/evals/scenes/*.json") |> Enum.sort()
      assert length(files) >= 6

      for file <- files do
        assert {:ok, turns} =
                 CharacterTalk.run_file(file, dry_run: true, print: fn _ -> :ok end),
               "scene #{file} failed"

        assert turns != [], "scene #{file} had no turns"
        assert Enum.all?(turns, &is_map(&1.mind_step)), "scene #{file} missing mind_step"
      end
    end
  end
end
