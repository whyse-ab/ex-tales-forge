defmodule TalesForge.Characters.Creation.SexTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.{Conversation, Parts, Read, Sex}
  alias TalesForge.Characters.Creation.Parts.Part
  alias TalesForge.Characters.Creation.Sex.Line
  alias TalesForge.Characters.Drafts.Term
  alias TalesForge.World.Adventures.Canon

  doctest Sex
  doctest Sex.Heading
  doctest Line

  describe "map/1, the one mapper" do
    test "he/him is male, she/her is female, anything else is not set" do
      assert Sex.map("he/him") == "male"
      assert Sex.map("She/Her") == "female"
      assert Sex.map("male") == "male"
      assert Sex.map("Female") == "female"

      for other <- ["they/them", "xe/xem", "he", "", "other", nil, 3] do
        assert Sex.map(other) == nil, inspect(other)
      end
    end

    test "a character definition: sex first, else the old pronouns, else not set" do
      assert Sex.of_definition(%{"sex" => "male", "pronouns" => "she/her"}) == "male"
      assert Sex.of_definition(%{"pronouns" => "she/her"}) == "female"
      assert Sex.of_definition(%{"pronouns" => "they/them"}) == nil
      assert Sex.of_definition(%{"pronouns" => "xe/xem"}) == nil
      assert Sex.of_definition(%{"name" => "Tam"}) == nil
    end

    test "the heading uses the name once sex is set, and Bearing before" do
      assert Sex.Heading.text("male", "Gav") == "How Gav carries himself"
      assert Sex.Heading.text("female", "Brin") == "How Brin carries herself"
      assert Sex.Heading.text("male", nil) == "How he carries himself"
      assert Sex.Heading.text("female", "  ") == "How she carries herself"
      assert Sex.Heading.text(nil, "Gav") == "Bearing"
      assert Sex.Heading.text(nil, nil) == "Bearing"
    end
  end

  describe "a draft saved with pronouns" do
    defp stored(parts, extra \\ %{}) do
      {:ok, talk} = Conversation.player_says(Conversation.new("tin_valley"), "Hello.")
      draft = %{CC.new("tin_valley", seed_key: "s") | conversation: talk, parts: parts}
      {:ok, opened} = Term.open(Term.encode(Map.merge(draft, extra)), "tin_valley")
      opened
    end

    test "he/him and she/her become the sex, with who set them" do
      for {old, sex} <- [{"he/him", "male"}, {"she/her", "female"}] do
        opened = stored(%{"pronouns" => %Part{value: old, set_by: :player, words: old, turn: 2}})

        assert %Part{value: ^sex, set_by: :player, turn: 2} = opened.parts["sex"]
        refute Map.has_key?(opened.parts, "pronouns")
      end

      assert %Part{set_by: :gm} =
               stored(%{"pronouns" => %Part{value: "she/her", set_by: :gm}}).parts["sex"]
    end

    test "they/them and own words leave the sex not set, and the draft still opens" do
      for old <- ["they/them", "xe/xem"] do
        opened = stored(%{"pronouns" => %Part{value: old, set_by: :player}})
        refute Map.has_key?(opened.parts, "sex")
        refute Map.has_key?(opened.parts, "pronouns")
      end
    end

    test "a sex already set is kept, and the old declined and cleared marks are dropped" do
      opened =
        stored(
          %{
            "sex" => %Part{value: "female", set_by: :player},
            "pronouns" => %Part{value: "he/him", set_by: :gm}
          },
          %{declined: %{"pronouns" => ["they/them"], "look" => ["Bald."]}, cleared: ["pronouns"]}
        )

      assert Parts.value(opened.parts, "sex") == "female"
      assert opened.declined == %{"look" => ["Bald."]}
      assert opened.cleared == []
    end
  end

  describe "Line: only a self-description sets the sex" do
    test "a word for it, or the chip phrase, about the player" do
      for {line, sex} <- [
            {"a fast talking young man", "male"},
            {"A woman, a miner from the west", "female"},
            {"I'm a boy of fourteen", "male"},
            {"Brin, a dwarven girl", "female"},
            {"My name is Brin, she/her", "female"},
            {"call me Senn, He/Him please", "male"},
            {"I use he/him", "male"},
            {"A dwarf, she/her, call her Brin", "female"},
            {"a female elf", "female"}
          ] do
        assert [{"sex", ^sex, _words}] = Line.read(line), line
      end
    end

    test "a bare he or she sets nothing" do
      for line <- [
            "He was a miner and she was not.",
            "he is a dwarf",
            "She came off the west road, and he followed",
            "give him a scar",
            "call her Brin"
          ] do
        assert Line.read(line) == [], line
      end
    end

    test "they/them, other words, someone else, a negation and compounds set nothing" do
      for line <- [
            "They/them",
            "my pronouns are they/them",
            "my brother is a man",
            "My sister, she/her, is a smith.",
            "Brin's father, a man of the hills",
            "not a man",
            "I'm no woman of the court",
            "a man-at-arms",
            "the human is fine",
            "a thief"
          ] do
        assert Line.read(line) == [], line
      end
    end

    test "the first self-description wins and its words are kept" do
      assert Line.read("Not my brother. I'm a woman, he/him in my head") ==
               [{"sex", "female", "woman"}]
    end

    test "Read.aliases carries it next to the canon reads" do
      canon = Canon.load("tin_valley")
      writes = Read.aliases("My name is Brin, a dwarven woman and a miner", canon)

      assert {"sex", "female", "woman"} in writes
      assert {"name", "Brin", "Brin"} in writes
      assert Enum.any?(writes, &match?({"people", "dwarf", _}, &1))
    end

    test "Gentry's first line sets the name and the sex (#1139)" do
      canon = Canon.load("tin_valley")

      writes =
        Read.aliases(
          "I am Kell Marrow, a human man, a former soldier turned sellsword. Warrior calling.",
          canon
        )

      assert Enum.any?(writes, &match?({"name", "Kell Marrow", _}, &1))
      assert Enum.any?(writes, &match?({"sex", "male", _}, &1))
    end

    test "a calling or a past after \"I am\" is not a name" do
      canon = Canon.load("tin_valley")

      for line <- ["I am a warrior", "I'm a former soldier"] do
        refute Enum.any?(Read.aliases(line, canon), &match?({"name", _, _}, &1)), line
      end
    end
  end
end
