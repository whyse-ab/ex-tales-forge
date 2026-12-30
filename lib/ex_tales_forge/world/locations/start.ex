defmodule TalesForge.World.Locations.Start do
  @moduledoc """
  The start of a character on a place's grid (#1366). Pure.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Landing
  alias TalesForge.World.Locations.Pack
  alias TalesForge.World.Locations.Position

  @doc false
  @spec of(map(), %{String.t() => [Grid.t()]}, {String.t(), String.t() | nil}) ::
          Position.t() | nil
  def of(world, grids, {id, location_id}) do
    case Pack.grid(grids, location_id, 0) do
      %Grid{} ->
        place = place(world, location_id)

        case place |> Map.get("starts", %{}) |> Map.get(id) do
          nil -> keeper(place, grids, {id, location_id})
          start -> resolve(grids, location_id, start)
        end || door(world, grids, location_id)

      nil ->
        nil
    end
  end

  @doc false
  @spec bar?(term()) :: boolean()
  def bar?(%{item: item, aliases: aliases}) do
    Enum.any?([item | List.wrap(aliases)], &(is_binary(&1) and &1 =~ ~r/\bbar\b/i))
  end

  def bar?(_none), do: false

  @doc false
  @spec collect(map(), [map()], {map(), String.t() | nil}) :: map()
  def collect(locations, npcs, {player, starting_location_id}) do
    entries = [{player, starting_location_id} | Enum.map(npcs, &{&1, &1["default_location_id"]})]

    Enum.reduce(entries, locations, &add_start/2)
  end

  defp add_start({%{"id" => id, "start" => start}, location_id}, locations)
       when not is_nil(start) and is_map_key(locations, location_id) do
    value = normalize!(start, id)

    Map.update!(locations, location_id, fn place ->
      Map.update(place, "starts", %{id => value}, &Map.put(&1, id, value))
    end)
  end

  defp add_start(_entry, locations), do: locations

  defp normalize!(name, _id) when is_binary(name) and name != "", do: name

  defp normalize!(cell, id) when is_list(cell) and length(cell) in [2, 3] do
    values = Enum.map(cell, &integer/1)
    if Enum.all?(values, &is_integer/1), do: values, else: bad!(cell, id)
  end

  defp normalize!(other, id), do: bad!(other, id)

  defp bad!(value, id) do
    raise ArgumentError,
          "character #{id}: start must name a fixture or a grid cell, got #{inspect(value)}"
  end

  defp integer(value) when is_integer(value), do: value

  defp integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {number, ""} -> number
      _other -> nil
    end
  end

  defp integer(_value), do: nil

  defp place(world, location_id) do
    case Map.get(world, "locations") do
      %{^location_id => %{} = place} -> place
      _other -> %{}
    end
  end

  defp keeper(%{"keeper" => id}, grids, {id, location_id}) when is_binary(id) do
    grid = Pack.grid(grids, location_id, 0)
    beside(grid, fixtures(grid, &bar?/1))
  end

  defp keeper(_place, _grids, _placed), do: nil

  defp resolve(grids, location_id, name) when is_binary(name) do
    grid = Pack.grid(grids, location_id, 0)
    wanted = name |> String.trim() |> String.downcase()

    beside(
      grid,
      fixtures(grid, fn cell ->
        Enum.any?([cell.item | List.wrap(cell.aliases)], fn term ->
          is_binary(term) and String.downcase(term) == wanted
        end)
      end)
    )
  end

  defp resolve(grids, location_id, [x, y]), do: resolve(grids, location_id, [x, y, 0])

  defp resolve(grids, location_id, [x, y, z])
       when is_integer(x) and is_integer(y) and is_integer(z) do
    with %Grid{} = grid <- Pack.grid(grids, location_id, z),
         true <- walkable?(grid, {x, y, z}) do
      Landing.land(grid, {x, y, z})
    else
      _other -> nil
    end
  end

  defp resolve(_grids, _location_id, _start), do: nil

  defp fixtures(grid, match?) do
    for {coord, cell} <- Enum.sort_by(grid.cells, fn {{x, y, z}, _cell} -> {z, y, x} end),
        match?.(cell),
        do: coord
  end

  defp beside(grid, fixtures) do
    candidates =
      for fixture <- fixtures,
          dir <- [:s, :e, :w, :n],
          cell = Position.neighbour(fixture, dir),
          walkable?(grid, cell),
          do: %Position{grid_id: grid.id, cell: cell, facing: dir}

    Enum.find(candidates, &walkable?(grid, Position.neighbour(&1.cell, &1.facing))) ||
      List.first(candidates)
  end

  defp walkable?(grid, coord), do: match?(%{blocks: false}, Grid.at(grid, coord))

  @doc false
  @spec door(map(), %{String.t() => [Grid.t()]}, String.t() | nil) :: Position.t() | nil
  def door(world, grids, location_id) do
    case Pack.grid(grids, location_id, 0) do
      %Grid{} = grid ->
        Position.start(grid) || first_inside_start(world, grid, location_id) ||
          Landing.first_walkable(grid)

      nil ->
        nil
    end
  end

  defp first_inside_start(world, grid, place_id) do
    case chosen_inside(world, grid, place_id) do
      {_id, coord} -> Landing.land(grid, coord)
      nil -> nil
    end
  end

  defp chosen_inside(world, grid, place_id) do
    locations = Map.get(world, "locations", %{})
    preferred = Map.get(world, "starting_location_id")

    children =
      for {id, %{"parent" => ^place_id, "at" => [x, y]}} <- locations,
          is_integer(x) and is_integer(y),
          match?(%{blocks: false}, Grid.at(grid, {x, y, 0})),
          do: {id, {x, y, 0}}

    Enum.find(children, fn {id, _coord} -> id == preferred end) ||
      children |> Enum.sort_by(&elem(&1, 0)) |> List.first()
  end
end
