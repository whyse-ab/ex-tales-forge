defmodule TalesForge.World.Locations.TerrainEvents do
  @moduledoc """
  Deterministic grounded terrain events for region-scale grids (#1062).

  Reads structured input `%{terrain: terrain, at: [x, y], seed: seed, time_of_day: period}`
  and returns `:quiet` or `{:event, kind}`. Most steps come back quiet. Each
  event kind is allowed only on terrains where it makes sense. Pure: no Repo,
  no LLM.
  """

  @type kind :: :cart_tracks | :weather_shift | :ore_outcrop | :distant_smoke | :muddy_ford
  @type input :: %{
          required(:terrain) => String.t() | nil,
          required(:at) => [integer()],
          required(:seed) => term(),
          required(:time_of_day) => String.t() | atom()
        }

  @allowed %{
    "valley road" => [:cart_tracks, :weather_shift, :distant_smoke],
    "tin hills" => [:ore_outcrop, :weather_shift, :distant_smoke],
    "pine woods" => [:weather_shift, :distant_smoke, :cart_tracks],
    "creek" => [:muddy_ford, :weather_shift],
    "scree" => [:ore_outcrop, :weather_shift, :distant_smoke]
  }

  @descriptions %{
    cart_tracks: "fresh cart tracks pressed into the ground",
    weather_shift: "a cold wind shifts down the valley",
    ore_outcrop: "a dark seam of tin ore shows in the exposed rock",
    distant_smoke: "a thin thread of smoke rises across the valley",
    muddy_ford: "a churned, muddy crossing marks the creek bank"
  }

  # 25% of cells produce a grounded event; 75% stay quiet.
  @event_threshold 25

  @doc "All terrain event kinds."
  @spec kinds() :: [kind()]
  def kinds, do: Map.keys(@descriptions)

  @doc "The event kinds allowed on `terrain`. Empty for unknown or door cells."
  @spec allowed(String.t() | nil) :: [kind()]
  def allowed(terrain) when is_binary(terrain), do: Map.get(@allowed, terrain, [])
  def allowed(_terrain), do: []

  @doc """
  Deterministic roll from structured input
  `%{terrain: terrain, at: [x, y], seed: seed, time_of_day: time_of_day}`.
  Returns `:quiet` or `{:event, kind}`.
  """
  @spec roll(input()) :: :quiet | {:event, kind()}
  def roll(%{terrain: terrain, at: [x, y], seed: seed, time_of_day: time_of_day})
      when is_binary(terrain) and is_integer(x) and is_integer(y) do
    case allowed(terrain) do
      [] ->
        :quiet

      kinds ->
        bucket = :erlang.phash2({seed, x, y, to_string(time_of_day)}, 100)

        if bucket < @event_threshold do
          {:event, Enum.at(kinds, rem(bucket, length(kinds)))}
        else
          :quiet
        end
    end
  end

  def roll(_input), do: :quiet

  @doc "Short grounded description of an event `kind` (atom or string)."
  @spec describe(kind() | String.t()) :: String.t() | nil
  def describe(kind) when is_atom(kind), do: Map.get(@descriptions, kind)

  def describe(kind) when is_binary(kind) do
    Enum.find_value(@descriptions, fn {k, text} ->
      if Atom.to_string(k) == kind, do: text
    end)
  end

  def describe(_kind), do: nil

  @doc "Prepends the terrain underfoot to `around_text` on a region grid."
  @spec with_underfoot(
          TalesForge.World.Locations.Grid.t(),
          TalesForge.World.Locations.Position.t(),
          String.t() | nil
        ) ::
          String.t() | nil
  def with_underfoot(%{scale: "region"} = grid, pos, around_text) do
    under =
      case TalesForge.World.Locations.Grid.at(grid, pos.cell) do
        %{item: item} -> "Underfoot: #{item}."
        nil -> nil
      end

    case Enum.reject([under, around_text], &is_nil/1) do
      [] -> nil
      parts -> Enum.join(parts, " ")
    end
  end

  def with_underfoot(_grid, _pos, around_text), do: around_text
end
