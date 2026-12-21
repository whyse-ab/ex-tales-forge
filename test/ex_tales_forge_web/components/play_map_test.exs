defmodule TalesForgeWeb.PlayMapTest do
  # Issue #1068: lettered entrances, numbered characters, the 'You' marker and named tones.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias TalesForge.World
  alias TalesForge.World.Locations.Pack, as: LocationPack
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions
  alias TalesForge.World.Pack
  alias TalesForgeWeb.PlayMap

  defp world(grid_id, cell) do
    "tin_valley"
    |> Pack.materialize([])
    |> Map.put("adventure_id", "tin_valley")
    |> Map.put("character", %{"id" => "pc"})
    |> Map.put("location_id", grid_id)
    |> Positions.put("pc", %Position{grid_id: grid_id, cell: cell, facing: :e})
  end

  defp html(world), do: render_component(&PlayMap.map_panel/1, map: World.map_view(world, %{}))
  defp q(html, sel), do: html |> LazyHTML.from_fragment() |> LazyHTML.query(sel)

  test "an entrance cell shows its letter and a stranger cell shows its number" do
    w =
      world("tin_valley_village", {3, 4, 0})
      |> Positions.put("npc", %Position{
        grid_id: "tin_valley_village",
        cell: {5, 4, 0},
        facing: :w
      })

    html = html(w)
    map = World.map_view(w, %{})
    inn = Enum.find(map.places, &(&1.name == "Valley Inn"))

    assert q(html, ~s([data-cell="#{inn.x},#{inn.y}"] [data-letter])) |> LazyHTML.text() ==
             inn.letter

    assert q(html, ~s([data-cell="5,4"] [data-character])) |> LazyHTML.text() == "1"
    assert q(html, "[data-place=valley_inn]") |> LazyHTML.text() =~ "#{inn.letter} Valley Inn"
    assert q(html, "[data-legend-character]") |> LazyHTML.text() =~ "1 Stranger"
  end

  test "the 'You' marker on an entrance keeps the letter and names it in the legend" do
    map = World.map_view(world("tin_valley_village", {3, 4, 0}), %{})
    inn = Enum.find(map.places, &(&1.name == "Valley Inn"))
    html = html(world("tin_valley_village", {inn.x, inn.y, 0}))

    cell = q(html, ~s([data-cell="#{inn.x},#{inn.y}"]))
    assert LazyHTML.query(cell, "#play-map-you") |> Enum.count() == 1
    assert LazyHTML.query(cell, "[data-letter]") |> LazyHTML.text() =~ inn.letter
    assert q(html, "#play-map-legend-you") |> LazyHTML.text() =~ "(at #{inn.letter} Valley Inn)"
  end

  test "empty map panel renders #play-map-empty with padding" do
    html = render_component(&PlayMap.map_panel/1, map: nil)
    empty = q(html, "#play-map-empty")
    assert Enum.count(empty) == 1
    assert LazyHTML.text(empty) =~ "No map for this place yet."
    assert html =~ ~r/id="play-map-empty"[^>]*class="[^"]*\bp-4\b/
  end

  test "every legend kind on every scale maps to a named tone" do
    for {_id, [grid | _]} <- LocationPack.grids("tin_valley"),
        {_c, %{item: kind}} <- grid.cells,
        kind != "floor" do
      refute PlayMap.tone(kind) == "paper", "#{grid.scale} kind #{kind} has no tone"
    end
  end
end
