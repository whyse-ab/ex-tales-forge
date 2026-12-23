defmodule TalesForge.Game.ProseTest do
  @moduledoc "Plain story prose cleanup and item appearance data checks (issue #1214)."
  use ExUnit.Case, async: true

  alias TalesForge.Game.Prose

  describe "plain/1" do
    test "removes ** emphasis marks and keeps the words" do
      assert Prose.plain("**Why** does this tally slip sit alone?") ==
               "Why does this tally slip sit alone?"
    end

    test "removes __ emphasis marks and keeps the words" do
      assert Prose.plain("__Who__ left it here?") == "Who left it here?"
    end

    test "leaves text with no marks unchanged" do
      text = "Lantern light pools across the damp slate."
      assert Prose.plain(text) == text
    end

    test "leaves a lone * in prose unchanged" do
      text = "She marks a single * beside the date."
      assert Prose.plain(text) == text
    end

    test "handles multiple spans, multi-word bold, single letters, snake_case and nil" do
      assert Prose.plain("**First** and **second span** with __three more words__.") ==
               "First and second span with three more words."

      assert Prose.plain("**I** saw guild_tally_slip.") == "I saw guild_tally_slip."
      assert Prose.plain(nil) == nil
    end
  end

  describe "priv/characters/items.json" do
    test "no item appearance contains Osric" do
      path = Application.app_dir(:ex_tales_forge, "priv/characters/items.json")
      %{"items" => items} = path |> File.read!() |> Jason.decode!()

      for item <- items do
        appearance = Map.get(item, "appearance", "")
        refute appearance =~ "Osric", "item #{item["id"]} appearance names Osric: #{appearance}"
      end
    end
  end
end
