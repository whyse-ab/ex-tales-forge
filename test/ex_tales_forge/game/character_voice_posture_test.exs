defmodule TalesForge.Game.CharacterVoicePostureTest do
  @moduledoc """
  #1224: the assembled CharacterVoice prompt of Aldo carries the maslow,
  concerns and stance of his active posture, and not the default hidden posture.
  """
  # async: false - the character talk harness runs real turns with the LLM stubbed by dry run
  use TalesForge.DataCase, async: false

  alias TalesForge.Ops.CharacterTalk

  @hidden "Keep his Guild bargain hidden"
  @hidden_focus "keep his bargain with the Guild hidden"

  defp prompt(scene) do
    base = %{
      adventure: "tin_valley",
      character: "aldo_of_brennick",
      place: "valley_inn",
      known: true,
      turns: ["Aldo, do you know who left these pins near the old mine tunnel?"]
    }

    {:ok, [turn]} = CharacterTalk.run_scene(Map.merge(base, scene), dry_run: true)
    [%{content: _system}, %{content: user}] = turn.messages
    "## You\n" <> json = user |> String.split("\n\n") |> hd()
    Jason.decode!(json)
  end

  test "a private confrontation with trust 0 puts the guarded cover posture in Aldo's prompt" do
    sheet = prompt(%{trust: 0, items: ["wagon_pin", "water_gate_pin"], witnesses: []})

    assert sheet["posture"] == "confronted_privately_guarded"
    assert sheet["maslow"] == "safety"
    assert sheet["stance"] =~ "invents no witnesses"
    assert Enum.any?(sheet["concerns"], &(&1 =~ "Hold a tight cover"))
    refute Enum.any?(sheet["concerns"], &(&1 =~ @hidden))
    refute sheet["concern_focus"] =~ @hidden_focus
  end

  test "a public confrontation before Marit with trust 0 puts the cornered posture in Aldo's prompt" do
    sheet =
      prompt(%{trust: 0, items: ["wagon_pin", "water_gate_pin"], witnesses: ["marit_harrow"]})

    assert sheet["posture"] == "exposed_publicly_cornered"
    assert sheet["maslow"] == "safety"
    assert sheet["stance"] =~ "way out"
    refute Enum.any?(sheet["concerns"], &(&1 =~ @hidden))
  end

  test "a public confrontation before Marit with trust 2 puts the confession posture in Aldo's prompt" do
    sheet =
      prompt(%{trust: 2, items: ["wagon_pin", "water_gate_pin"], witnesses: ["marit_harrow"]})

    assert sheet["posture"] == "exposed_publicly_trusted"
    assert sheet["maslow"] == "belonging"
    assert sheet["stance"] =~ "confesses"
    refute Enum.any?(sheet["concerns"], &(&1 =~ @hidden))
  end

  test "with no tunnel evidence Aldo keeps his default hidden posture" do
    sheet = prompt(%{trust: 0, items: [], witnesses: []})

    refute Map.has_key?(sheet, "posture")
    refute Map.has_key?(sheet, "stance")
    assert sheet["maslow"] == "esteem"
    assert Enum.any?(sheet["concerns"], &(&1 =~ @hidden))
  end
end
