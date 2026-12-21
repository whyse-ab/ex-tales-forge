defmodule TalesForge.World.VisualPromptTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.VisualPrompt, as: Style
  alias TalesForge.World
  alias TalesForge.World.VisualPrompt

  doctest VisualPrompt

  setup_all do
    pack = World.pack("tin_valley", [])
    {:ok, places: pack.locations, grids: World.grids("tin_valley")}
  end

  test "a room grid gives meters, landmarks, fixture appearances and an eye-level view", ctx do
    grid = World.place_grid(ctx.grids, "valley_inn", 0)
    {:ok, prompt} = VisualPrompt.place(ctx.places["valley_inn"], grid)

    assert prompt =~
             "Eye-level first-person establishing view, looking in from the main door on the north wall"

    assert prompt =~ "of Valley Inn (building)"
    assert prompt =~ "20 m wide and 20 m deep"
    assert prompt =~ "open hearth at the north, center"
    assert prompt =~ "barrels at the northwest"
    assert prompt =~ "table throughout"
    assert prompt =~ "hearth: a wide stone hearth with a crackling fire"
    assert prompt =~ "Context: A timber inn"
    refute prompt =~ "floor at"
    refute prompt =~ "wall at"
    assert prompt =~ Style.style()
    assert prompt =~ Style.scene_era()
    assert String.ends_with?(prompt, "No people, no text, labels, map borders, or UI.")
  end

  test "a settlement grid gives an elevated panoramic view and scaled size", ctx do
    grid = World.place_grid(ctx.grids, "tin_valley_village", 0)

    place =
      Map.put(
        ctx.places["tin_valley_village"],
        "appearance",
        "Mud lanes between low stone houses."
      )

    {:ok, prompt} = VisualPrompt.place(place, grid)

    assert prompt =~ "Elevated panoramic establishing view of Tin Valley village (settlement)"
    assert prompt =~ "400 m wide and 400 m deep"
    assert prompt =~ "Valley Inn at the northwest"
    refute prompt =~ "Eye-level"
  end

  test "a region grid gives kilometers", ctx do
    grid = World.place_grid(ctx.grids, "tin_valley_region", 0)

    {:ok, prompt} =
      VisualPrompt.place(
        %{"name" => "Tin Valley", "appearance" => "Hills.", "scale" => "region"},
        grid
      )

    assert prompt =~ "4 km wide and 4 km deep"
    assert prompt =~ "Elevated panoramic"
  end

  test "a place with no grid builds from its markdown fields", ctx do
    {:ok, prompt} = VisualPrompt.place(ctx.places["valley_inn"])
    assert prompt =~ "Eye-level first-person establishing view of the interior of Valley Inn"
    assert prompt =~ "bar counter: a worn bar"
    refute prompt =~ "Layout:"
    refute prompt =~ "wide and"
  end

  test "blank required fields give the missing fields" do
    assert VisualPrompt.place(%{"name" => "Yard", "appearance" => " "}) ==
             {:error, {:missing_visual_fields, ["appearance"]}}

    assert VisualPrompt.place(%{appearance: "Mud."}) ==
             {:error, {:missing_visual_fields, ["name"]}}
  end
end
