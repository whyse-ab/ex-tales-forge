defmodule TalesForge.Game.CharacterVoice.MindStepSocialRollTest do
  @moduledoc """
  #1244 (decision 0116): the turn's resolved social roll reaches the mind
  step, the tail shows the roll line, and a live social roll at a present
  character counts as an addressed turn for that character.
  """
  # async: false - the character talk harness runs real turns
  use TalesForge.DataCase, async: false

  @moduletag :capture_log

  alias TalesForge.Characters.Mind
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Game.CharacterTalk.Capture
  alias TalesForge.Game.Turn
  alias TalesForge.Ops.CharacterTalk.Trace

  @aldo "aldo_of_brennick"
  @pins ["wagon_pin", "water_gate_pin"]

  defp open(scene) do
    {:ok, game_id} = GameTalk.open("tin_valley")
    on_exit(fn -> GameTalk.close(game_id) end)

    :ok =
      GameTalk.setup(
        game_id,
        @aldo,
        Map.merge(
          %{place: "valley_inn", trust: 0.0, items: [], witnesses: [], known: true},
          scene
        )
      )

    game_id
  end

  defp play(game_id, line, type, target, params, opts \\ []) do
    action =
      PlayerAction.encode(%PlayerAction{
        overall_intent: line,
        action: %SingleAction{action_type: type, target: target, parameters: params}
      })

    {:ok, _} =
      Turn.run(game_id, {line, action}, Keyword.put(opts, :adapters, Capture.adapters(true, nil)))

    {messages, mind_step} = Capture.drain()
    {messages, mind_step}
  end

  defp prefix(user) do
    [prefix_part, _] = String.split(user, "\n\n## Your mind right now\n", parts: 2)
    prefix_part |> String.split("\n\n") |> hd()
  end

  describe "addressed turns" do
    test "a speak turn with a social roll passes it into Mind.step/2 and the tail has the roll line" do
      game_id = open(%{items: @pins})

      {_messages, step} =
        play(game_id, "I intimidate Aldo", :speak, @aldo, %{"skill" => "intimidation"})

      assert step.character_id == @aldo
      assert %{skill: "intimidation", outcome: outcome} = step.deltas.roll
      assert outcome in ~w(success partial_success failure)
      tail = Mind.tail(step.deltas)
      assert tail =~ "The speaker's intimidation"
    end

    test "a /say turn with a social roll passes it into Mind.step/2" do
      game_id = open(%{})

      {_, step} =
        play(
          game_id,
          "/say You will regret this, Aldo. to Aldo",
          :talk,
          nil,
          %{"skill" => "intimidation"},
          said: true
        )

      assert step.character_id == @aldo
      assert %{skill: "intimidation"} = step.deltas.roll
    end

    test "a /say turn with a social roll shows the roll line in ## Your mind right now" do
      game_id = open(%{})

      {:ok, _} =
        GameTalk.say(%{game_id: game_id, slug: @aldo, words: "Good evening."}, dry_run: true)

      {messages, step} =
        play(
          game_id,
          "/say Tell me the truth, Aldo. to Aldo",
          :talk,
          nil,
          %{"skill" => "persuasion"},
          said: true
        )

      assert %{skill: "persuasion"} = step.deltas.roll
      user = List.last(messages).content
      [_, tail_and_turn] = String.split(user, "

## Your mind right now
", parts: 2)
      [tail, _] = String.split(tail_and_turn, "

## This turn
", parts: 2)
      assert tail =~ "The speaker's persuasion"
    end

    test "a turn without a roll has no roll line, and the ## You prefix is unchanged" do
      game_id = open(%{})

      {:ok, first} =
        GameTalk.say(%{game_id: game_id, slug: @aldo, words: "Good evening, Aldo."},
          dry_run: true
        )

      {:ok, second} =
        GameTalk.say(%{game_id: game_id, slug: @aldo, words: "How is the inn?"}, dry_run: true)

      assert first.mind_step.deltas.roll == nil
      refute Mind.tail(second.mind_step.deltas) =~ "The speaker's"

      {_, rolled} =
        play(game_id, "I persuade Aldo to help", :speak, @aldo, %{"skill" => "persuasion"})

      assert %{skill: "persuasion"} = rolled.deltas.roll
      assert Mind.tail(rolled.deltas) =~ "The speaker's persuasion"

      {:ok, third} =
        GameTalk.say(%{game_id: game_id, slug: @aldo, words: "Nice evening."}, dry_run: true)

      [_, user2] = second.messages
      [_, user3] = third.messages
      assert prefix(user3.content) == prefix(user2.content)

      {rolled_messages, _} =
        play(
          game_id,
          "/say Please help me, Aldo. to Aldo",
          :talk,
          nil,
          %{"skill" => "persuasion"},
          said: true
        )

      assert prefix(List.last(rolled_messages).content) == prefix(user2.content)
    end

    test "a non-social roll on an addressed turn changes nothing" do
      game_id = open(%{})
      {_, step} = play(game_id, "I read Aldo's face", :speak, @aldo, %{"skill" => "insight"})
      assert step.deltas.roll == nil
      refute Mind.tail(step.deltas) =~ "The speaker's"
    end
  end

  describe "live social roll at a present character" do
    test "'I intimidate Aldo' rolls intimidation and runs a mind step for Aldo" do
      game_id = open(%{items: @pins})
      {_, step} = play(game_id, "I intimidate Aldo", :other, nil, %{"skill" => "intimidation"})

      assert step.character_id == @aldo
      assert %{skill: "intimidation"} = step.deltas.roll
      assert Trace.format(step) =~ "roll: intimidation "
    end

    test "a live social roll that names nobody present runs no mind step" do
      game_id = open(%{})

      {_, step} =
        play(game_id, "I intimidate the guard", :other, nil, %{"skill" => "intimidation"})

      assert step == nil
    end

    test "an ambient turn runs no mind step" do
      game_id = open(%{})
      {_, step} = play(game_id, "/look", :look, nil, %{})
      assert step == nil
    end
  end
end
