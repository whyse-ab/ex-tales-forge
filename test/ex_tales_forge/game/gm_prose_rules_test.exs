defmodule TalesForge.Game.GmProseRulesTest do
  @moduledoc """
  The GM's prose rules after the Jev baseline (decision 2026-10-07, "How the
  GM plays Brenna"): no default echo of the player's line, a rare deliberate
  echo as the one exception, and no "on the house" by default. Stock gestures
  are no longer banned phrase by phrase: the gestures of recent turns are
  listed as spent (`TalesForge.Game.Checks.Gestures`).
  """
  use ExUnit.Case, async: true

  alias TalesForge.AI.Prompt.Files

  @banned [
    "tilts her head",
    "on the house",
    "hands on her apron",
    "wipes her hands",
    "leans on the counter"
  ]

  test "the default GM prompt forbids restating the player's line" do
    gm = Files.gm_system()

    assert gm =~ "React, do not restate"
    assert gm =~ "Never open by echoing, quoting or paraphrasing"
    assert gm =~ "used rarely: echoing the last two or three words"
    refute gm =~ "Do not repeat the player's words back"
  end

  test "the default GM prompt rules out default generosity" do
    assert Files.gm_system() =~ ~s(nothing is "on the house" by default)
  end

  # Decision 2026-10-08 "GM tics: track recent gestures as off-limits; drop
  # phrase-by-phrase bans" (TalesForge.Game.Checks.Gestures).
  test "the default GM prompt spends recent gestures instead of banning phrases" do
    gm = Files.gm_system()

    refute gm =~ "Banned stock phrases"
    for phrase <- @banned -- ["on the house"], do: refute(gm =~ ~s("#{phrase}"))
    assert gm =~ ~s|Sometimes the per-turn state has "Recent exchange": those replies are told|
    assert gm =~ "nor the same motion with the same body part or prop"
  end

  # #1016: a person without a name gets a label from one feature, never a
  # number. #1029: the prose mentions one or two visible details from the
  # facts, and invents no object.
  test "the GM and scene prompts ask for feature labels and grounded details" do
    for prompt <- [Files.gm_system(), Files.scene_system()] do
      assert prompt =~ "A person without a name gets a short label from one feature"
      assert prompt =~ ~s|Never tell two people apart by a number ("the second guild man")|
      assert prompt =~ "Mention at most one or two visible details from the facts."
      refute prompt =~ "the one detail that matters"
    end
  end
end
