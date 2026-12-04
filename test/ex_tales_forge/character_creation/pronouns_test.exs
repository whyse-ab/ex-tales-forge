defmodule TalesForge.CharacterCreation.PronounsTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.{Pronouns, Read}
  alias TalesForge.Game.WorldCanon

  doctest Pronouns

  test "the heading follows the pronouns; own words and none read as they" do
    assert Pronouns.heading("he/him") == "How he carries himself"
    assert Pronouns.heading("she/her") == "How she carries herself"
    assert Pronouns.heading("they/them") == "How they carry themselves"
    assert Pronouns.heading("xe/xem") == "How they carry themselves"
    assert Pronouns.heading(nil) == "How they carry themselves"
  end

  test "a line names the pronouns only by the whole chip phrase, never by a bare he" do
    canon = WorldCanon.load("tin_valley")

    assert {"pronouns", "he/him", "He/Him"} in Read.aliases("Call me Senn, He/Him please.", canon)

    refute Enum.any?(
             Read.aliases("He was a miner and she was not.", canon),
             &match?({"pronouns", _, _}, &1)
           )
  end
end
