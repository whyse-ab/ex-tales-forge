defmodule TalesForge.Characters.Creation.EditTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.{Conversation, Edit, Parts}
  alias TalesForge.Characters.Creation.Parts.Part
  alias TalesForge.Characters.Drafts.Term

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

  test "sex: male or female in any case; anything else is not a sex" do
    {:ok, d} = Edit.put(draft(), "sex", "Female")
    assert %Part{value: "female", set_by: :player} = d.parts["sex"]

    {:ok, d} = Edit.put(draft(), "sex", "male")
    assert %Part{value: "male", set_by: :player} = d.parts["sex"]

    for other <- ["they/them", "xe/xem", "he/him", "other"] do
      assert Edit.put(draft(), "sex", other) == {:error, :unknown_id}, other
    end

    assert Edit.put(draft(), "pronouns", "he/him") == {:error, :unknown_part}
  end

  test "a blank save clears the sex" do
    {:ok, d} = Edit.put(draft(), "sex", "male")
    {:ok, d} = Edit.put(d, "sex", "")
    refute Map.has_key?(d.parts, "sex")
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
