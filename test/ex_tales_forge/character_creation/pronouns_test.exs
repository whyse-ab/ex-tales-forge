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

  describe "only the player's own pronouns set the part" do
    test "a self-reference or the phrase on its own sets them" do
      for {line, chip} <- [
            {"I use he/him", "he/him"},
            {"I'm she/her, a miner", "she/her"},
            {"my pronouns are they/them", "they/them"},
            {"pronouns: they/them", "they/them"},
            {"call me Brin, he/him", "he/him"},
            {"A dwarf, she/her, call her Brin", "she/her"},
            {"she/her", "she/her"},
            {"I'm Brin, she/her", "she/her"},
            {"My name is Brin, she/her", "she/her"},
            {"my name is Brin (they/them)", "they/them"},
            {"My name's Tam, he/him, and I worked the mines", "he/him"},
            {"Call me Senn, he/him", "he/him"},
            {"I am called Wren, they/them", "they/them"},
            {"Brin, she/her, a miner from the west", "she/her"},
            {"They/them", "they/them"}
          ] do
        assert [{"pronouns", ^chip, _words}] = Pronouns.read(line), line
      end
    end

    test "a line about someone else sets nothing" do
      for line <- [
            "my brother is he/him",
            "My brother, he/him",
            "My sister is she/her",
            "My name is Brin and my brother is he/him",
            "My name is Brin. My sister, she/her, is a smith.",
            "My mentor, they/them, taught me the trade",
            "I'm a miner, my sister, she/her",
            "my friend uses she/her",
            "Brin's sister is she/her",
            "I think my sister is she/her",
            "I'm a miner. My mentor uses they/them.",
            "he is a dwarf"
          ] do
        assert Pronouns.read(line) == [], line
      end
    end
  end
end
