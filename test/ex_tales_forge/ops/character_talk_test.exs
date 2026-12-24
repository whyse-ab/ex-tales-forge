defmodule TalesForge.Ops.CharacterTalkTest do
  @moduledoc """
  The character talk harness (#1218). The LLM caller is a stub, so no test
  calls the network.
  """
  # async: false - the stub records prompts in the test process, and the
  # harness starts sessions of its own.
  use TalesForge.DataCase, async: false

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Ops.CharacterTalk

  @scene_file "priv/evals/scenes/aldo_confronted_privately.json"

  defp counts do
    %{
      sessions: Repo.aggregate(GameSession, :count),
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
    test "the prompt has the place, witnesses, items, trust, player identity and turn 2 talk history" do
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

      assert {:ok, exchanges} = CharacterTalk.run_scene(scene, caller: stub())
      assert length(exchanges) == 2
      assert Enum.all?(exchanges, &(&1.reply == "Aldo says little."))

      [first, second] = prompts()

      assert first =~ "You are in Valley Inn."
      assert first =~ "rolled sleeves dusted with flour"
      refute first =~ "fighting braids"
      assert first =~ "On the ground: an oiled iron water-gate pin"
      assert first =~ "wagon pin wrapped in waxed cloth"
      assert first =~ ~s("relationship": 3.0)
      assert first =~ "The person speaking to you is Maren Hald, a woman (she/her)."
      assert first =~ "Maren Hald says to you: <<player_text>>I found this wagon pin"
      refute first =~ "recent talk"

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

      assert {:ok, _exchanges} = CharacterTalk.run_scene(scene, caller: stub())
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

      assert {:ok, exchanges} =
               CharacterTalk.run_scene(scene,
                 caller: caller,
                 dry_run: true,
                 print: fn _ -> :ok end
               )

      assert Enum.map(exchanges, & &1.reply) == [nil, nil]
      assert List.last(exchanges).messages |> List.last() |> Map.get(:content) =~ "Again."
    end
  end

  describe "scripted scene file" do
    test "runs the starter scene and writes the Markdown transcript" do
      assert {:ok, scene} = CharacterTalk.read_scene(@scene_file)

      assert {:ok, exchanges} =
               CharacterTalk.run_file(@scene_file, caller: stub("Aldo looks away."))

      assert CharacterTalk.markdown(scene, exchanges) == """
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

             ## Turn 2

             **Player:** Old Rook saw a broad-shouldered man in a soldier's cloak walk toward the west road at dusk. Was that you?

             **Reply:** Aldo looks away.

             ## Turn 3

             **Player:** I only want the wagons to roll on time. Tell me the truth and I will keep it between us.

             **Reply:** Aldo looks away.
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
      assert {:ok, exchanges} = CharacterTalk.repl(scene, read_line, caller: stub(), print: print)
      assert Enum.map(exchanges, & &1.player) == ["Hello.", "Who are you?"]

      assert Agent.get(out, & &1) |> Enum.reverse() == [
               "Aldo says little.\n",
               "Aldo says little.\n"
             ]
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
end
