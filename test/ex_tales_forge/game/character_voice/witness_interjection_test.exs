defmodule TalesForge.Game.CharacterVoice.WitnessInterjectionTest do
  @moduledoc """
  #1257: when the player pushes the addressed character hard, one present
  witness steps in. The turns are real turns, as `mix character.talk` plays them.
  """
  # async: false - the character talk harness runs real turns
  use TalesForge.DataCase, async: false

  @moduletag :capture_log

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Game.CharacterTalk.Capture
  alias TalesForge.Game.CharacterVoice.MindStep.Interjection
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Place
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State
  alias TalesForge.Game.Turn
  alias TalesForge.Ops.CharacterTalk.Trace

  @aldo "aldo_of_brennick"
  @marit "marit_harrow"
  @brenna "innkeep"
  @pins ["wagon_pin", "water_gate_pin"]
  @press "Aldo, these pins came from the tunnel. Tell me the truth."

  defp open(witnesses, items \\ @pins) do
    {:ok, game_id} = GameTalk.open("tin_valley")
    on_exit(fn -> GameTalk.close(game_id) end)

    :ok =
      GameTalk.setup(game_id, @aldo, %{
        place: "valley_inn",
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

  defp user(turn), do: List.last(turn.messages).content

  defp you_prefix(text), do: text |> String.split("\n\n", parts: 2) |> hd()

  defp character(game_id, slug) do
    Repo.one(from c in GameCharacter, where: c.game_session_id == ^game_id and c.slug == ^slug)
  end

  defp social(game_id) do
    line = "I intimidate Aldo"

    action =
      PlayerAction.encode(%PlayerAction{
        overall_intent: line,
        action: %SingleAction{
          action_type: :other,
          target: nil,
          parameters: %{"skill" => "intimidation"}
        }
      })

    {:ok, _} = Turn.run(game_id, {line, action}, adapters: Capture.adapters(true, nil))
    Capture.drain()
  end

  defp deltas(fields) do
    Map.merge(
      %{trust_delta: 0.0, pressure: 0, strategy: "deny", mood: "calm", roll: nil, witnesses: []},
      fields
    )
  end

  defp witness(slug, fields \\ %{}) do
    Map.merge(%{slug: slug, host?: true, extraversion: 5, interjected_turn: nil}, fields)
  end

  describe "pure trigger" do
    test "each of the five conditions fires on its own" do
      assert Interjection.triggered?(deltas(%{trust_delta: -0.15}))
      assert Interjection.triggered?(deltas(%{pressure: 2}))
      assert Interjection.triggered?(deltas(%{strategy: "leave"}))
      assert Interjection.triggered?(deltas(%{strategy: "threaten_quietly"}))
      assert Interjection.triggered?(deltas(%{mood: "cornered"}))
      assert Interjection.triggered?(deltas(%{mood: "angry"}))

      assert Interjection.triggered?(
               deltas(%{roll: %{skill: "intimidation", outcome: "success"}})
             )

      assert Interjection.triggered?(
               deltas(%{roll: %{skill: "intimidation", outcome: "failure"}})
             )
    end

    test "a calm turn, a failed social roll alone and a partial success alone do not fire" do
      refute Interjection.triggered?(deltas(%{}))
      refute Interjection.triggered?(deltas(%{trust_delta: -0.05, mood: "guarded"}))
      refute Interjection.triggered?(deltas(%{trust_delta: 0.05, mood: "warm"}))

      refute Interjection.triggered?(
               deltas(%{roll: %{skill: "persuasion", outcome: "partial_success"}})
             )
    end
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

      assert Interjection.pick([witness("marit_harrow"), witness("elin_harrow")], 3).slug ==
               "elin_harrow"
    end

    test "a witness on cooldown is skipped, and all on cooldown means none" do
      marit = witness("marit_harrow", %{interjected_turn: 2})
      brenna = witness("innkeep", %{extraversion: 8})
      assert Interjection.pick([marit, brenna], 3).slug == "innkeep"
      assert Interjection.pick([marit], 3) == nil
      assert Interjection.pick([marit], 4).slug == "marit_harrow"

      assert Interjection.pick([witness("marit_harrow", %{interjected_turn: 3})], 3).slug ==
               "marit_harrow"
    end
  end

  describe "the real turn" do
    test "a witness steps in, the section sits in the mind tail, and the prefix stays" do
      with_marit = open([@marit])
      alone = open([])
      turn = say(with_marit, @press)
      same = say(alone, @press)

      assert %{slug: @marit, name: "Marit Harrow", turn: 1} = turn.mind_step.interjection
      text = user(turn)
      assert text =~ "## Someone steps in\nMarit Harrow is here and steps in"
      [_, tail] = String.split(text, "\n\n## Your mind right now\n", parts: 2)
      [mind, rest] = String.split(tail, "## Someone steps in", parts: 2)
      assert mind != ""
      assert rest =~ "## This turn"
      refute rest =~ "## Your mind right now"

      assert String.starts_with?(you_prefix(text), "## You\n")
      assert you_prefix(text) == you_prefix(user(same))
      assert hd(turn.messages).content == hd(same.messages).content
      assert Trace.format(turn.mind_step) =~ "interjection: marit_harrow"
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

    test "a calm turn with Marit present adds no interjection section" do
      {:ok, game_id} = GameTalk.open("tin_valley")
      on_exit(fn -> GameTalk.close(game_id) end)

      :ok =
        GameTalk.setup(game_id, @aldo, %{
          place: "valley_inn",
          trust: 0.0,
          items: [],
          witnesses: [@marit],
          known: true
        })

      turn = say(game_id, "Aldo, how is the weather on the pass?")
      assert @marit in turn.mind_step.deltas.witnesses
      refute Interjection.triggered?(turn.mind_step.deltas)
      refute user(turn) =~ "Someone steps in"
      refute Trace.format(turn.mind_step) =~ "interjection"
      assert character(game_id, @marit).runtime["interjected_turn"] == nil
    end

    test "cooldown: the next trigger turn skips Marit, and the turn after can pick her again" do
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

    test "with Marit and Brenna Holt present, exactly one witness is named, the one the picker chooses" do
      game_id = open([@marit, @brenna])
      turn = say(game_id, @press)
      assert Enum.sort(turn.mind_step.deltas.witnesses) == ["innkeep", "marit_harrow"]
      assert turn.mind_step.interjection.slug == @brenna
      text = user(turn)
      assert text =~ "## Someone steps in\nBrenna Holt is here"
      refute text =~ "Marit Harrow is here and steps in"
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

      line = "/say " <> @press <> " to Aldo of Brennick"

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
      assert text =~ "## Someone steps in\nBrenna Holt is here and steps in"
    end
  end

  describe "social roll" do
    defp fresh_social(want, items, tries) do
      Enum.find_value(1..tries, fn _n ->
        game_id = open([@marit], items)
        {messages, step} = social(game_id)
        if get_in(step, [:deltas, :roll, :outcome]) == want, do: {messages, step}
      end)
    end

    test "a social roll turn gives the GM the interjection in a per-turn section" do
      result = fresh_social("failure", [], 40) || fresh_social("success", [], 40)
      assert {messages, step} = result
      assert Interjection.triggered?(step.deltas)
      assert %{slug: @marit} = step.interjection
      text = Enum.map_join(messages, "\n", & &1.content)
      assert text =~ "## Someone steps in\nMarit Harrow is here and steps in"
    end

    test "a social roll turn with no trigger has no interjection section" do
      assert {messages, step} = fresh_social("partial_success", [], 60)
      refute Interjection.triggered?(step.deltas)
      text = Enum.map_join(messages, "\n", & &1.content)
      refute text =~ "Someone steps in"
      refute Trace.format(step) =~ "interjection"
    end
  end
end
