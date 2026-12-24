defmodule TalesForge.Ops.CharacterTalkTraceRollTest do
  @moduledoc """
  #1244 (decision 0116): the `mix character.talk` trace prints the social
  roll of the mind step when the step had one.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Ops.CharacterTalk.Trace

  defp step(roll) do
    %{
      character_id: "aldo_of_brennick",
      gut: nil,
      gut_reason: "INTENT_JEV off",
      strategy: "obfuscate",
      deltas: %{
        trust_before: 0.0,
        trust: -0.15,
        mood_before: "calm",
        mood: "tense",
        posture_before: "default",
        posture_id: "confronted_privately_guarded",
        pressure: 1,
        strategy: "obfuscate",
        move_kind: :pressure,
        facts_floor?: false,
        witnesses: [],
        posture_witness?: false,
        evidence?: true,
        roll: roll
      }
    }
  end

  test "prints the roll line when the step had a social roll" do
    text = Trace.format(step(%{skill: "intimidation", outcome: "success"}))
    assert text =~ "\nroll: intimidation success"

    assert Trace.block(step(%{skill: "intimidation", outcome: "success"})) =~
             "roll: intimidation success"

    assert Trace.markdown(step(%{skill: "persuasion", outcome: "failure"})) =~
             "roll: persuasion failure"
  end

  test "prints no roll line when the step had no social roll" do
    refute Trace.format(step(nil)) =~ "roll:"
    refute Trace.format(Map.update!(step(nil), :deltas, &Map.delete(&1, :roll))) =~ "roll:"
    assert Trace.format(nil) == "no mind step"
  end
end
