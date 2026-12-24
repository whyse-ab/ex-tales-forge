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

  describe "strip_leading_copy/2" do
    @confrontation ~s("Steward," I say sharply, holding up the tally slip. "This slip bears the Guild seal and wagon dates in your own hand — and it was hidden in a waxed bundle in the old tunnel beside these two oiled pins. Care to explain?")
    @reaction ~s(Osric Vane looks at the slip with a small, smug smile, ink-stained fingers folding together once. "Those are old notes, nothing more.")

    test "removes a leading word-for-word copy of the player's words" do
      reply = @confrontation <> " " <> @reaction
      assert Prose.strip_leading_copy(reply, @confrontation) == @reaction
    end

    test "leaves a reply that does not start with the player's words unchanged" do
      assert Prose.strip_leading_copy(@reaction, @confrontation) == @reaction
    end

    test "keeps a reply that is only the copied input unchanged" do
      assert Prose.strip_leading_copy(@confrontation, @confrontation) == @confrontation

      assert Prose.strip_leading_copy("  " <> @confrontation <> "  ", @confrontation) ==
               "  " <> @confrontation <> "  "
    end

    test "matches across curly and straight quotes, letter case, extra spaces and wrapping quotes" do
      curly_case =
        "  \u201CSTEWARD,\u201D   i  say\nsharply, holding up the tally slip. " <>
          "\u201Cthis slip bears the guild seal and wagon dates in your own hand — " <>
          "and it was hidden in a waxed bundle in the old tunnel beside these two oiled pins. " <>
          "care to explain?\u201D\n\n" <> @reaction

      assert Prose.strip_leading_copy(curly_case, @confrontation) == @reaction

      wrapped = "\u201CCare to explain?\u201D\n" <> @reaction
      assert Prose.strip_leading_copy(wrapped, "Care to explain?") == @reaction

      single_wrapped = "'Care to explain?' " <> @reaction
      assert Prose.strip_leading_copy(single_wrapped, "Care to explain?") == @reaction
    end

    test "leaves a reply that repeats only the last few words unchanged" do
      echo = ~s("Care to explain?" Osric Vane repeats with a small, smug smile.)
      assert Prose.strip_leading_copy(echo, @confrontation) == echo
    end

    test "leaves blank player words, nil reply and partial-word matches unchanged" do
      assert Prose.strip_leading_copy(@reaction, nil) == @reaction
      assert Prose.strip_leading_copy(@reaction, "") == @reaction
      assert Prose.strip_leading_copy(@reaction, "   ") == @reaction
      assert Prose.strip_leading_copy(nil, @confrontation) == nil

      assert Prose.strip_leading_copy("Good evenings are rare.", "Good evening") ==
               "Good evenings are rare."

      assert Prose.strip_leading_copy("Good evening, traveler.", "Good evening") ==
               "Good evening, traveler."
    end
  end

  describe "wrap_stream/2" do
    @confrontation ~s("Steward," I say sharply, holding up the tally slip. "This slip bears the Guild seal and wagon dates in your own hand — and it was hidden in a waxed bundle in the old tunnel beside these two oiled pins. Care to explain?")

    test "holds back chunks that are still a leading copy and streams once the reply differs" do
      me = self()
      stream = Prose.wrap_stream(&send(me, {:emitted, &1}), @confrontation)

      stream.({:text, ~s("Steward," I say sharply,)})
      stream.({:text, @confrontation})
      stream.({:text, @confrontation <> "\n\n"})
      stream.({:text, @confrontation <> "\n\nOsric Vane looks"})
      stream.({:text, @confrontation <> "\n\nOsric Vane looks at the slip."})

      refute_received {:emitted, {:text, ~s("Steward," I say sharply,)}}
      assert_received {:emitted, {:text, "Osric Vane looks"}}
      assert_received {:emitted, {:text, "Osric Vane looks at the slip."}}
      refute_received {:emitted, _}
    end

    test "streams immediately when the reply diverges from a partial prefix or never matches" do
      me = self()
      stream = Prose.wrap_stream(&send(me, {:emitted, &1}), "Care to explain?")

      stream.({:text, ~s("Care)})
      refute_received {:emitted, _}

      stream.({:text, ~s("Careful now," Osric says.)})
      assert_received {:emitted, {:text, ~s("Careful now," Osric says.)}}

      stream.(:reset)
      assert_received {:emitted, :reset}
    end
  end
end
