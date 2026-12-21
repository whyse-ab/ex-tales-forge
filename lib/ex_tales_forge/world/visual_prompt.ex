defmodule TalesForge.World.VisualPrompt do
  @moduledoc """
  Builds the establishing image prompt of a place from its data (decision 0091).

  The place map comes from `TalesForge.World.Pack`. The optional grid
  (`TalesForge.World.Locations.Grid`) adds the real size of the place and where
  its key features are. A building or a room gets an eye-level view from the
  main door. A settlement or a region gets an elevated panoramic view.
  The style line and era guard come from `TalesForge.Characters.VisualPrompt`.
  """

  alias TalesForge.Characters.VisualPrompt, as: Style
  alias TalesForge.World.Locations.Grid

  @required ["name", "appearance"]
  @background ["wall", "floor"]
  @interiors ["building", "room"]
  @backdrop "No people, no text, labels, map borders, or UI."

  @doc """
  The establishing prompt of `place`, or the missing visual fields.

      iex> TalesForge.World.VisualPrompt.place(%{"name" => "Yard"})
      {:error, {:missing_visual_fields, ["appearance"]}}
  """
  @spec place(map(), Grid.t() | nil) ::
          {:ok, String.t()} | {:error, {:missing_visual_fields, [String.t()]}}
  def place(place, grid \\ nil) do
    p = Map.new(place, fn {k, v} -> {to_string(k), v} end)

    case Enum.filter(@required, &blank?(p[&1])) do
      [] -> {:ok, prompt(p, grid)}
      missing -> {:error, {:missing_visual_fields, missing}}
    end
  end

  defp prompt(p, grid) do
    scale = p["scale"] || (grid && grid.scale)

    [
      "#{view(scale, grid)} of #{String.trim(p["name"])}#{scale_text(scale)}.",
      "Appearance: #{String.trim(p["appearance"])}",
      fixtures(p),
      prose(p["blurb"]),
      grid && size(grid),
      grid && layout(grid),
      Style.style(),
      Style.scene_era(),
      @backdrop
    ]
    |> Enum.reject(&blank?/1)
    |> Enum.join(" ")
  end

  defp view(scale, grid) when scale in @interiors do
    case grid && entrance(grid) do
      nil ->
        "Eye-level first-person establishing view of the interior"

      side ->
        "Eye-level first-person establishing view, looking in from the main door on the #{side} wall,"
    end
  end

  defp view(_scale, _grid), do: "Elevated panoramic establishing view"

  defp scale_text(nil), do: ""
  defp scale_text(scale), do: " (#{scale})"

  defp fixtures(p) do
    seen = Enum.map(List.wrap(p["appearances"]), &to_string/1)
    named = Enum.map(seen, &(&1 |> String.split(":") |> hd() |> String.trim()))
    rest = Enum.reject(List.wrap(p["fixtures"]), &(to_string(&1) in named))

    [
      seen != [] && "Fixtures: #{Enum.join(seen, "; ")}.",
      rest != [] && "Also: #{Enum.join(rest, ", ")}."
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.join(" ")
  end

  defp prose(nil), do: nil
  defp prose(text), do: "Context: #{String.trim(text)}"

  defp size(grid) do
    {w, h} = dims(grid)

    "The place is #{length_text(w * grid.cell_m)} wide and #{length_text(h * grid.cell_m)} deep, north at the top."
  end

  defp length_text(m) when m >= 1000, do: "#{trim_number(m / 1000)} km"
  defp length_text(m), do: "#{trim_number(m)} m"

  defp trim_number(n) when is_float(n) and n == trunc(n), do: Integer.to_string(trunc(n))
  defp trim_number(n) when is_float(n), do: :erlang.float_to_binary(n, decimals: 1)
  defp trim_number(n), do: Integer.to_string(n)

  defp dims(grid) do
    {xs, ys} = grid.cells |> Map.keys() |> Enum.map(fn {x, y, _} -> {x, y} end) |> Enum.unzip()
    {Enum.max(xs) + 1, Enum.max(ys) + 1}
  end

  defp layout(grid) do
    dims = dims(grid)

    grid.cells
    |> Enum.reject(fn {_c, cell} -> background?(cell.item, grid, dims) end)
    |> Enum.group_by(fn {_c, cell} -> cell.item end, fn {coord, _} -> area(coord, dims) end)
    |> Enum.sort_by(fn {item, _} -> first_cell(grid, item) end)
    |> Enum.map_join("; ", fn {item, areas} -> anchor(item, Enum.uniq(areas)) end)
    |> case do
      "" -> nil
      lines -> "Layout: #{lines}."
    end
  end

  defp background?(item, grid, {w, h}),
    do: item in @background or length(Grid.find(grid, item)) * 4 > w * h

  defp first_cell(grid, item),
    do: grid |> Grid.find(item) |> hd() |> then(fn {x, y, z} -> {z, y, x} end)

  defp anchor(item, areas) when length(areas) >= 4, do: "#{item} throughout"
  defp anchor(item, areas), do: "#{item} at the #{Enum.join(areas, ", ")}"

  defp area({x, y, _z}, {w, h}) do
    case band(y, h, ["north", "", "south"]) <> band(x, w, ["west", "", "east"]) do
      "" -> "center"
      name -> name
    end
  end

  defp band(i, n, names), do: Enum.at(names, min(div(i * 3, n), 2))

  defp entrance(grid) do
    case Enum.find(grid.cells, fn {_c, cell} -> entrance?(cell) end) do
      nil -> nil
      {{x, y, _}, _} -> side(x, y, dims(grid))
    end
  end

  defp entrance?(cell),
    do: cell.item == "main door" or "entrance" in List.wrap(cell.aliases)

  defp side(_x, 0, _), do: "north"
  defp side(_x, y, {_w, h}) when y == h - 1, do: "south"
  defp side(0, _y, _), do: "west"
  defp side(_x, _y, _), do: "east"

  defp blank?(v), do: v in [nil, false] or (is_binary(v) and String.trim(v) == "")
end
