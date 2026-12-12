defmodule TalesForge.Characters.Creation.CuesTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation.Cues

  test "nil and blank are no cue" do
    assert Cues.parse(nil) == {:ok, nil}
    assert Cues.parse("") == {:ok, nil}
    assert Cues.parse(" \n\t ") == {:ok, nil}
  end

  test "a cue is trimmed" do
    assert Cues.parse("  A green cloak.  ") == {:ok, "A green cloak."}
  end

  test "a cue is cut to the maximum and has no trailing space after the cut" do
    assert Cues.max_length() == 300
    {:ok, cue} = Cues.parse(String.duplicate("word ", 200))
    assert String.length(cue) <= 300
    assert cue == String.trim_trailing(cue)

    {:ok, exact} = Cues.parse(String.duplicate("a", 300))
    assert String.length(exact) == 300
    {:ok, cut} = Cues.parse(String.duplicate("a", 301))
    assert String.length(cut) == 300
  end

  test "multibyte text is cut by characters, not bytes" do
    {:ok, cue} = Cues.parse(String.duplicate("å", 400))
    assert String.length(cue) == 300
  end

  test "anything but a string is :bad_text" do
    assert Cues.parse(7) == {:error, :bad_text}
    assert Cues.parse(["wary"]) == {:error, :bad_text}
  end
end
