defmodule TalesForge.Game.BrennaReworkTest do
  @moduledoc """
  Brenna rework (decision 2026-10-07, Fredrik via Case): a warm, chatty barkeep
  who enjoys running the tavern, without the default brush-off; a lead by
  turn 2; GM prose cleanup.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.Prompt.Files
  alias TalesForge.Characters
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Pack

  defp brenna do
    "tin_valley" |> Pack.load() |> Map.fetch!(:npcs) |> Enum.find(&(&1["id"] == "innkeep"))
  end

  test "Brenna is a warm, chatty host: higher extraversion and agreeableness, calmer" do
    brenna = brenna()
    traits = brenna["motivations"]["personality_traits"]

    assert traits["extraversion"] == 8
    assert traits["agreeableness"] == 8
    assert traits["neuroticism"] == 3
    assert brenna["personality"] =~ "Warm, chatty"
    assert brenna["personality"] =~ "enjoys running the tavern"
    assert brenna["motivations"]["mood"] == "cheerful"
    refute brenna["motivations"]["current_concern"]["focus"] =~ "strangers"
    assert brenna["maslow"] == "belonging"
    assert [%{"focus" => "a lively, safe common room"}] = brenna["concerns"]
    assert length(brenna["hooks"]) == 5
  end

  test "a session's NPC Actor sheet carries Brenna with her hooks" do
    {:ok, default} = Sessions.create_session(%{adventure_id: "tin_valley"})

    new = Characters.actor_sheet(default.id, "innkeep", [])
    assert new =~ ~s("hooks")
    assert new =~ "Osric Vane"
    assert new =~ ~s("mood": "cheerful")
    refute new =~ "armed strangers"
  end

  # The task rule that pushed a lead by turn 2 is gone (#899).
  test "the GM prompt has no rule that pushes a lead, and asks for clean, second-person prose" do
    gm = Files.gm_system()

    refute gm =~ "second turn at the latest"
    refute gm =~ "without waiting to be asked"
    assert gm =~ "do not default to suspicion, flat voices or brush-offs"
    assert gm =~ "Always second person"
    # Refined 2026-10-07 (no default echo; a rare deliberate echo is the exception).
    assert gm =~ "React, do not restate"
    assert gm =~ "Gestures and stock lines wear out"

    scene = Files.scene_system()
    assert scene =~ "Never name a person the character does not know"
  end
end
