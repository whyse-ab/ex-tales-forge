defmodule TalesForge.Game.CharacterVoice.WitnessInterjectionTest do
  @moduledoc """
  #1257, #1311: one present witness steps in with one short line only when
  the player makes the exchange public. The turns are real turns, as
  `mix character.talk` plays them. Ids come from the adventure fixture.
  """
  use TalesForge.DataCase, async: true

  @moduletag :capture_log

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Game.CharacterTalk.Capture
  alias TalesForge.Game.CharacterVoice.MindStep.Interjection
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Place
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State
  alias TalesForge.Game.Turn
  alias TalesForge.Ops.CharacterTalk.Trace

  @pack Ids.adventure(Ids.game_features())
  @place Ids.start_place_id()
  @here Enum.filter(@pack.npcs, &(&1["default_location_id"] == @place))

  # The addressed character has the lowest extraversion here, so a witness
  # wins the pick on extraversion.
  @addressed Enum.min_by(@here, fn npc ->
               get_in(npc, ["motivations", "personality_traits", "extraversion"]) || 0
             end)
  @others @here
          |> Enum.reject(&(&1["id"] == @addressed["id"]))
          |> Enum.sort_by(fn npc ->
            get_in(npc, ["motivations", "personality_traits", "extraversion"]) || 0
          end)
  @quiet List.first(@others)
  @loud List.last(@others)

  @aldo @addressed["id"]
  @aldo_name @addressed["name"]
  @marit @quiet["id"]
  @marit_name @quiet["name"]
  @brenna @loud["id"]
  @brenna_name @loud["name"]
  @pins Enum.take(Ids.player_item_ids(), 2)

  @press_private "#{@addressed["name"]}, these pins came from the tunnel. Tell me the truth."
  @press "I shout at #{@addressed["name"]}: these pins came from the tunnel. Tell me the truth!"

  defp open(witnesses, items \\ @pins) do
    {:ok, game_id} = GameTalk.open(@pack.adventure_id)

    :ok =
      GameTalk.setup(game_id, @aldo, %{
        place: @place,
        trust: 0.0,
        items: items,
        witnesses: witnesses,
        known: true
      })

    game_id
  end

  defp say(game_id, words, opts \\ []) do
    {:ok, turn} = GameTalk.say(%{game_id: game_id, slug: @aldo, words: words}, opts)
    turn
  end

  # Plays the player's `words` to the addressed character as one `/say` turn
  # with the typed intent that Jev gives: the action type and its parameters.
  defp act(game_id, words, {type, parameters}) do
    line = "/say #{words} to #{@aldo_name}"
    %{outcome: {:said, _text}} = Talk.player(game_id, Cast.player(game_id), line)

    action =
      PlayerAction.encode(%PlayerAction{
        overall_intent: words,
        action: %SingleAction{action_type: type, target: @aldo, parameters: parameters}
      })

    {:ok, _} =
      Turn.run(game_id, {line, action}, said: true, adapters: Capture.adapters(true, nil))

    {messages, mind_step} = Capture.drain()
    %{messages: messages, mind_step: mind_step}
  end

  defp user(turn), do: List.last(turn.messages).content

  defp you_prefix(text), do: text |> String.split("\n\n", parts: 2) |> hd()

  defp character(game_id, slug) do
    Repo.one(from c in GameCharacter, where: c.game_session_id == ^game_id and c.slug == ^slug)
  end

  defp social(game_id) do
    line = "I persuade #{@aldo_name}"

    action =
      PlayerAction.encode(%PlayerAction{
        overall_intent: line,
        action: %SingleAction{
          action_type: :other,
          target: nil,
          parameters: %{"skill" => "persuasion"}
        }
      })

    {:ok, _} = Turn.run(game_id, {line, action}, adapters: Capture.adapters(true, nil))
    Capture.drain()
  end

  defp witness(slug, fields \\ %{}) do
    Map.merge(%{slug: slug, host?: true, extraversion: 5, interjected_turn: nil}, fields)
  end

  describe "pure picker" do
    test "a host of the place wins over a non-host" do
      host = witness("zed", %{host?: true, extraversion: 1})
      guest = witness("amy", %{host?: false, extraversion: 9})
      assert Interjection.pick([guest, host], 3).slug == "zed"
    end

    test "then higher extraversion, then the alphabetical slug" do
      quiet = witness("amy", %{extraversion: 4})
      loud = witness("zed", %{extraversion: 8})
      assert Interjection.pick([quiet, loud], 3).slug == "zed"

      assert Interjection.pick([witness("b_two"), witness("a_one")], 3).slug == "a_one"
    end

    test "a witness on cooldown is skipped, and all on cooldown means none" do
      marit = witness(@marit, %{interjected_turn: 2})
      brenna = witness(@brenna, %{extraversion: 8})
      assert Interjection.pick([marit, brenna], 3).slug == @brenna
      assert Interjection.pick([marit], 3) == nil
      assert Interjection.pick([marit], 4).slug == @marit

      assert Interjection.pick([witness(@marit, %{interjected_turn: 3})], 3).slug == @marit
    end
  end

  describe "one-to-one talk stays private (#1311)" do
    test "1: ordinary talk with a social roll of success or failure has no interjection" do
      for want <- ["success", "failure"] do
        result =
          Enum.find_value(1..40, fn _n ->
            game_id = open([@marit, @brenna], [])
            {messages, step} = social(game_id)
            if get_in(step, [:deltas, :roll, :outcome]) == want, do: {messages, step}
          end)

        assert {messages, step} = result
        assert Enum.sort(step.deltas.witnesses) == Enum.sort([@marit, @brenna])
        assert Map.get(step, :interjection) == nil
        text = Enum.map_join(messages, "\n", & &1.content)
        refute text =~ "Someone steps in"
      end
    end

    test "2: a pressing one-to-one turn, and a tense or guarded mood, has no interjection" do
      # Low trust makes the addressed character guarded, a state that the old
      # mind-step trigger could turn into an interjection.
      game_id = open([@marit, @brenna])
      :ok = GameTalk.setup(game_id, @aldo, %{trust: -0.5})
      turn = say(game_id, @press_private)
      assert turn.mind_step.deltas.mood in ["tense", "guarded"]
      assert Map.get(turn.mind_step, :interjection) == nil
      refute user(turn) =~ "Someone steps in"
      refute Trace.format(turn.mind_step) =~ "interjection"

      for words <- [
            "I whisper to #{@aldo_name}: these pins came from the tunnel. Tell me the truth.",
            "#{@aldo_name}, I am only talking with you. How do you feel today?"
          ] do
        turn = say(open([@marit, @brenna]), words)
        assert Map.get(turn.mind_step, :interjection) == nil
        refute user(turn) =~ "Someone steps in"
      end
    end

    test "3: a shout, or words to everyone, lets one witness step in" do
      for words <- [
            @press,
            "Everyone here, listen: #{@aldo_name}, tell me the truth about the pins."
          ] do
        turn = say(open([@marit, @brenna]), words)
        assert %{slug: slug} = turn.mind_step.interjection
        assert slug in [@marit, @brenna]
        assert user(turn) =~ "## Someone steps in"
      end
    end

    test "4: when the player names another present character, that character may step in" do
      words = "#{@aldo_name}, these pins came from the tunnel. Tell me the truth, #{@marit_name}."
      turn = say(open([@marit, @brenna]), words)
      assert %{slug: @marit} = turn.mind_step.interjection
      assert user(turn) =~ "## Someone steps in\n#{@marit_name} is here and steps in"
    end

    test "5: an open threat in front of others lets one witness step in" do
      words = "#{@aldo_name}, tell me the truth or I will kill you."
      turn = act(open([@marit, @brenna]), words, {:speak, %{"skill" => "intimidation"}})
      assert %{slug: slug} = turn.mind_step.interjection
      assert slug in [@marit, @brenna]
      assert user(turn) =~ "## Someone steps in"
    end

    test "a question about a killing stays private" do
      for words <- ["#{@aldo_name}, who killed the miller?", "The wolves attacked the wagon."] do
        turn = say(open([@marit, @brenna]), words)
        assert Map.get(turn.mind_step, :interjection) == nil
        refute user(turn) =~ "## Someone steps in"
      end
    end

    test "an attack that the player does lets one witness step in" do
      turn = act(open([@marit, @brenna]), "I punch #{@aldo_name}.", {:combat, %{}})
      assert %{slug: slug} = turn.mind_step.interjection
      assert slug in [@marit, @brenna]
      assert user(turn) =~ "## Someone steps in"
    end

    test "6: the system prompt keeps one-to-one replies in the addressed character's own words" do
      system =
        File.read!(
          Path.join(:code.priv_dir(:ex_tales_forge), "prompts/character_voice_system.txt")
        )

      assert system =~
               "A reply to one-to-one talk is only your own words, unless the \"## Someone steps in\" section is present."

      assert system =~ "A plain yes or an oath to your terms closes them"
      assert system =~ "stands up or walks to another person in the same place"

      turn = say(open([@marit, @brenna]), @press_private)
      assert hd(turn.messages).content == system
    end
  end

  describe "the real turn" do
    test "a witness steps in, the section sits in the mind tail, and the prefix stays" do
      with_marit = open([@marit])
      alone = open([])
      turn = say(with_marit, @press)
      same = say(alone, @press)

      assert %{slug: @marit, name: @marit_name, turn: 1} = turn.mind_step.interjection
      text = user(turn)
      assert text =~ "## Someone steps in\n#{@marit_name} is here and steps in"
      [_, tail] = String.split(text, "\n\n## Your mind right now\n", parts: 2)
      [mind, rest] = String.split(tail, "## Someone steps in", parts: 2)
      assert mind != ""
      assert rest =~ "## This turn"
      refute rest =~ "## Your mind right now"

      assert String.starts_with?(you_prefix(text), "## You\n")
      assert you_prefix(text) == you_prefix(user(same))
      assert hd(turn.messages).content == hd(same.messages).content
      assert Trace.format(turn.mind_step) =~ "interjection: #{@marit}"
      assert character(with_marit, @marit).runtime["interjected_turn"] == 1
    end

    test "with no witness, the pressing turns add no interjection section" do
      game_id = open([])

      for _n <- 1..3 do
        turn = say(game_id, @press)
        refute user(turn) =~ "Someone steps in"
        assert Map.get(turn.mind_step, :interjection) == nil
        refute Trace.format(turn.mind_step) =~ "interjection"
      end
    end

    test "a calm turn with the quiet witness present adds no interjection section" do
      game_id = open([@marit], [])
      turn = say(game_id, "#{@aldo_name}, how is the weather on the pass?")
      assert @marit in turn.mind_step.deltas.witnesses
      refute user(turn) =~ "Someone steps in"
      refute Trace.format(turn.mind_step) =~ "interjection"
      assert character(game_id, @marit).runtime["interjected_turn"] == nil
    end

    test "cooldown: the next trigger turn skips the witness, and the turn after can pick it again" do
      game_id = open([@marit])
      first = say(game_id, @press)
      assert first.mind_step.interjection.slug == @marit

      second = say(game_id, @press)
      assert second.mind_step.interjection == :cooldown
      refute user(second) =~ "Someone steps in"
      assert Trace.format(second.mind_step) =~ "interjection: none (cooldown)"
      assert character(game_id, @marit).runtime["interjected_turn"] == 1

      third = say(game_id, @press)
      assert third.mind_step.interjection.slug == @marit
      assert user(third) =~ "## Someone steps in"
      assert character(game_id, @marit).runtime["interjected_turn"] == 3
    end

    test "with two witnesses present, exactly one witness is named, the one the picker chooses" do
      game_id = open([@marit, @brenna])
      turn = say(game_id, @press)
      assert Enum.sort(turn.mind_step.deltas.witnesses) == Enum.sort([@brenna, @marit])
      assert turn.mind_step.interjection.slug == @brenna
      text = user(turn)
      assert text =~ "## Someone steps in\n#{@brenna_name} is here"
      refute text =~ "#{@marit_name} is here and steps in"
      assert character(game_id, @brenna).runtime["interjected_turn"] == 1
      assert character(game_id, @marit).runtime["interjected_turn"] == nil
    end

    test "a failed reply writes no interjected_turn" do
      game_id = open([@marit])
      caller = fn _messages -> {:error, :boom} end

      assert {:error, _} =
               GameTalk.say(%{game_id: game_id, slug: @aldo, words: @press}, caller: caller)

      assert character(game_id, @marit).runtime["interjected_turn"] == nil
    end

    test "computing the same turn number twice picks the same witness" do
      game_id = open([@marit, @brenna])
      first = say(game_id, @press)
      assert first.mind_step.interjection.slug == @brenna
      assert character(game_id, @brenna).runtime["interjected_turn"] == 1

      line = "/say " <> @press <> " to " <> @aldo_name

      intent = %PlayerAction{
        overall_intent: line,
        action: %SingleAction{action_type: :talk}
      }

      again =
        {Sessions.get_session!(game_id), 1}
        |> State.new({line, intent}, said: true)
        |> PremiseCheck.Step.check()
        |> Rolls.apply()
        |> Place.settle()
        |> Prompt.build()

      assert %{slug: slug, turn: 1} = again.prompt.context.mind_step.interjection
      assert slug == first.mind_step.interjection.slug
      text = Enum.map_join(again.prompt.messages, "\n", & &1.content)
      assert text =~ "## Someone steps in\n#{@brenna_name} is here and steps in"
    end
  end
end
