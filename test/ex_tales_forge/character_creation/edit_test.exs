defmodule TalesForge.CharacterCreation.EditTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.{Conversation, Edit, Parts}
  alias TalesForge.CharacterCreation.Parts.Part
  alias TalesForge.CharacterDrafts.Term

  defp draft do
    {:ok, talk} = Conversation.player_says(Conversation.new("tin_valley"), "Hello.")
    %{CC.new("tin_valley", seed_key: "e") | conversation: talk}
  end

  test "a text part is the player's, on one line, cut to its limit, and the GM never replaces it" do
    long = "A patched green cloak,\nhood up;\u2028" <> String.duplicate("x", 400)
    {:ok, d} = Edit.put(draft(), "look", long)

    %Part{value: look, set_by: :player, words: words, turn: 1} = d.parts["look"]
    assert words == look
    assert String.length(look) == 300
    assert look =~ "A patched green cloak, hood up; x"
    refute look =~ ~r/[\n\x{2028}]/u

    assert Parts.put(d.parts, {"look", "A red hood.", nil}, {:gm, 2}) == {:error, :player_set}
  end

  test "an edit is kept when the draft is stored and opened again" do
    {:ok, d} = Edit.put(draft(), "name", "  Senn of the West Road  ")
    {:ok, opened} = Term.open(Term.encode(d), "tin_valley")

    assert %Part{value: "Senn of the West Road", set_by: :player} = opened.parts["name"]
  end

  test "people, class and origin take a canon id; the words are its label" do
    {:ok, d} = Edit.put(draft(), "origin", "miner")
    assert %Part{value: "miner", words: "Miner", set_by: :player} = d.parts["origin"]

    assert Edit.put(draft(), "origin", "dragon-rider") == {:error, :unknown_id}
  end

  test "pronouns: a chip is the chip; own words are kept as written, cut to 40" do
    {:ok, d} = Edit.put(draft(), "pronouns", "She/Her")
    assert %Part{value: "she/her", set_by: :player} = d.parts["pronouns"]

    {:ok, d} = Edit.put(draft(), "pronouns", "xe/xem " <> String.duplicate("y", 60))
    assert String.length(Parts.value(d.parts, "pronouns")) == 40
  end

  test "blank text clears the part; a GM value cleared is declined" do
    {:ok, d} = Edit.put(draft(), "origin", "miner")
    {:ok, d} = Edit.put(d, "origin", " \n ")
    refute Map.has_key?(d.parts, "origin")
    assert d.declined == %{}

    gm = %{draft() | parts: Parts.put_all(%{}, [{"look", "A green cloak.", nil}], {:gm, 1})}
    {:ok, d} = Edit.put(gm, "look", "")
    refute Map.has_key?(d.parts, "look")
    assert d.declined == %{"look" => ["A green cloak."]}
    assert Edit.put(draft(), "slip", "") == {:error, :unknown_part}
  end

  test "an unknown part, a leaning and a non-string change nothing" do
    assert Edit.put(draft(), "slip", "x") == {:error, :unknown_part}
    assert Edit.put(draft(), "str", "strong") == {:error, :unknown_part}
    assert Edit.put(draft(), "look", nil) == {:error, :empty}
  end

  test "the editable keys are parts" do
    assert Enum.all?(Edit.keys(), &(&1 in Parts.keys()))
  end
end
