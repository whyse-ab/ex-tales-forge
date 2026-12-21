defmodule TalesForge.Characters.VisualPromptTest do
  use ExUnit.Case, async: true
  doctest TalesForge.Characters.VisualPrompt

  alias TalesForge.Characters.{GameCharacter, VisualPrompt, Visuals}

  @style_line "Grounded adult heroic fantasy, realistic oil-and-ink book-plate illustration with subtle matte brushwork and natural chiaroscuro, not cartoonish, not a modern photograph."

  @character %{
    "id" => "brakka",
    "name" => "Brakka",
    "race" => "dwarf",
    "role" => "smith",
    "appearance" => "A broad woman with a braided red beard.",
    "motivations" => %{"mood" => "gruff", "personality_traits" => %{"conscientiousness" => 8}}
  }

  test "a complete adventure character gives a turnaround prompt with race, gear, angle and no-prop cues" do
    assert {:ok, prompt} = VisualPrompt.turnaround(@character)
    assert prompt =~ "Brakka, a dwarf smith"
    assert prompt =~ @style_line
    assert prompt =~ "seldom above 1.5 m; dwarf women have beards"
    assert prompt =~ "braided red beard"
    assert prompt =~ "Demeanor: gruff."
    assert prompt =~ "well kept"
    assert prompt =~ "left: straight-on front view"
    assert prompt =~ "center: 45-degree three-quarter view"
    assert prompt =~ "right: full side profile"
    assert prompt =~ "only their clothes and personal items"
    assert prompt =~ "no furniture, tables, counters, walls, or background props"
    assert prompt =~ "neutral grey background"
  end

  test "innkeep loads cleanly and its turnaround prompt has no bar furniture" do
    assert {:ok, %{character: innkeep}} = Visuals.find("innkeep", "tin_valley")
    assert {:ok, prompt} = VisualPrompt.turnaround(innkeep)
    assert prompt =~ "Brenna Holt, a human innkeep"
    assert prompt =~ "stout woman in her forties"
    refute prompt =~ "behind the bar"
  end

  test "a player character map with class, mood and ocean works" do
    pc = %{
      "name" => "Aelin",
      "race" => "elf",
      "class" => "ranger",
      "appearance" => "Tall, with a green hood.",
      "mood" => "watchful",
      "ocean" => %{"conscientiousness" => 2}
    }

    assert {:ok, prompt} = VisualPrompt.turnaround(pc)
    assert prompt =~ "elf ranger"
    assert prompt =~ "seldom below 1.75 m"
    assert prompt =~ "worn, stained and patched"
  end

  test "a GameCharacter struct works" do
    gc = %GameCharacter{name: "Tam", race: "human", role: "guard", mood: "calm", extra: %{}}
    assert {:ok, prompt} = VisualPrompt.turnaround(Map.put(gc, :appearance, "Short and grey."))
    assert prompt =~ "honest daily wear"
  end

  test "each missing or blank visual field is named" do
    for {key, field} <- [{"appearance", "appearance"}, {"race", "race"}, {"role", "role"}] do
      assert {:error, {:missing_visual_fields, [^field]}} =
               VisualPrompt.turnaround(Map.put(@character, key, " "))
    end

    no_mood = Map.put(@character, "motivations", %{})

    assert {:error, {:missing_visual_fields, ["demeanor/mood"]}} =
             VisualPrompt.turnaround(no_mood)

    assert {:error, {:missing_visual_fields, missing}} = VisualPrompt.turnaround(%{})
    assert missing == VisualPrompt.required_fields()
  end

  test "turnaround adds the painterly oil-plate style and tightened medieval-fantasy wardrobe guard" do
    assert {:ok, prompt} = VisualPrompt.turnaround(@character)
    assert prompt =~ @style_line
    assert prompt =~ "not cartoonish, not a modern photograph"
    assert prompt =~ "Pre-industrial medieval-fantasy clothing"
    assert prompt =~ "hand-stitched linen, roughspun wool, leather"
    assert prompt =~ "collarless laced or belted wool cloaks, surcoats, and tunics"
    assert prompt =~ "forged buckles"
    assert prompt =~ "flat-soled turned-leather boots"
    assert prompt =~ "strictly no modern clothing, notched lapels, modern collars, zippers"
    assert prompt =~ "chunky treaded combat soles"
    assert prompt =~ "modern factory-made boots"
    assert prompt =~ "left: straight-on front view"
    assert prompt =~ "no furniture, tables, counters, walls, or background props"
  end

  test "scene keeps the description and adds the painterly style and tightened medieval-fantasy era guard" do
    prompt = VisualPrompt.scene("  Elin at the inn door  ")
    assert String.starts_with?(prompt, "Elin at the inn door ")
    assert prompt =~ @style_line
    assert prompt =~ "not cartoonish, not a modern photograph"
    assert prompt =~ "Pre-industrial medieval-fantasy setting and attire"
    assert prompt =~ "collarless laced or belted wool cloaks, surcoats, and tunics"
    assert prompt =~ "flat-soled turned-leather boots"
    assert prompt =~ "candlelight, hearth firelight, or iron lanterns"
    assert prompt =~ "strictly no modern clothing, notched lapels, modern collars, zippers"
    assert prompt =~ "chunky treaded combat soles"
    assert prompt =~ "modern factory-made boots"
    assert prompt =~ "electric or shaded lamps"
    assert prompt =~ "modern props"
  end
end
