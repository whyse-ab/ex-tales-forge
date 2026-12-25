defmodule TalesForge.Characters.ElaraHaldTest do
  # Issue #1264: the Tin Valley player character is Elara Hald, with a portrait.
  use ExUnit.Case, async: true

  alias TalesForge.Characters.VisualPrompt
  alias TalesForge.Visuals
  alias TalesForge.World.Pack

  test "the tin_valley pack has Elara Hald with a 75-point sheet and a complete turnaround prompt" do
    pack = Pack.load("tin_valley")
    pc = pack.player_character

    assert pc["id"] == "elara_hald"
    assert pc["name"] == "Elara Hald"
    assert pc["stats"] |> Map.values() |> Enum.sum() == 75

    assert {:ok, prompt} = VisualPrompt.turnaround(pc)
    assert prompt =~ "Pre-industrial medieval-fantasy clothing"
    assert prompt =~ "fitted russet-brown wool tunic"
    assert prompt =~ "worn forest-green roughspun wool travel cloak"
    assert prompt =~ "flat-soled turned-leather riding boots"
    assert pc["ocean"]["conscientiousness"] == 5
    assert prompt =~ "clothes and gear show honest daily wear"
  end

  test "Elara Hald's portrait resolves by convention and exists on disk" do
    assert Visuals.portrait_url("tin_valley", "elara_hald") ==
             "/images/characters/tin_valley/elara_hald_portrait.webp"

    path =
      Path.join([
        Application.app_dir(:ex_tales_forge, "priv/static"),
        "images/characters/tin_valley/elara_hald_portrait.webp"
      ])

    assert File.regular?(path)
  end
end
