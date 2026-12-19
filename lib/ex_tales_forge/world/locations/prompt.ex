defmodule TalesForge.World.Locations.Prompt do
  @moduledoc """
  The surroundings line block for the GM prompt (docs/design-locations.md):
  what the player character sees from its stored position
  (`TalesForge.World.Locations.Positions`), recomputed every turn.
  """

  alias TalesForge.World.Clock
  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Surroundings
  alias TalesForge.World.Locations.View

  @doc "What the player character sees, as prompt lines; nil when it has no position."
  @spec surroundings(map()) :: String.t() | nil
  def surroundings(world) do
    case View.of(world, get_in(world, ["character", "id"])) do
      {%Grid{scale: "region"} = grid, pos} -> region_surroundings(world, grid, pos)
      {grid, pos} -> grid |> Surroundings.of(pos) |> Surroundings.text()
      nil -> nil
    end
  end

  defp region_surroundings(world, grid, pos) do
    terrain =
      case Grid.at(grid, pos.cell) do
        %{item: item} -> ["terrain: #{item}"]
        nil -> []
      end

    tick = Map.get(world, "world_tick", Clock.default_start_tick())
    time = ["time of day: #{Clock.period(tick)}"]
    nearby = grid |> Surroundings.of(pos) |> Surroundings.text()
    lines = terrain ++ time ++ if(nearby == "", do: [], else: [nearby])
    Enum.join(lines, "\n")
  end
end
