defmodule TalesForge.World.Features do
  @moduledoc """
  World features of a session, fixed when the session is created and stored
  as `world_state["features"]`. Changing what new sessions get never changes
  an existing session; a session without the key has no features.

  - `"inn_world"` (every new Tin Valley session): the places and people
    around the Valley Inn, from the pack extension `extensions/inn_world/`.

  Design: ex-tales-forge
  `docs/design-tin-valley-world.md`.
  """

  @known ~w(inn_world)

  @typedoc "A known feature name."
  @type t :: String.t()

  @doc """
  The features a new session gets: `inn_world`.
  """
  @spec for_new_session() :: [t()]
  def for_new_session do
    normalize(["inn_world"])
  end

  @doc ~S"""
  Known features in load order, without duplicates and without unknown
  features.

      iex> TalesForge.World.Features.normalize(["nope", "inn_world", "inn_world"])
      ["inn_world"]
      iex> TalesForge.World.Features.normalize(["nope"])
      []
  """
  @spec normalize([String.t()] | nil) :: [t()]
  def normalize(features) do
    wanted = MapSet.new(List.wrap(features))

    Enum.filter(@known, &MapSet.member?(wanted, &1))
  end

  @doc ~S"""
  The features of a world_state (or intent context).

      iex> TalesForge.World.Features.of(%{"features" => ["inn_world"]})
      ["inn_world"]
      iex> TalesForge.World.Features.of(%{})
      []
  """
  @spec of(map() | nil) :: [t()]
  def of(%{"features" => features}) when is_list(features), do: normalize(features)
  def of(_world), do: []

  @doc "True when the world_state has `feature`."
  @spec on?(map() | nil, t()) :: boolean()
  def on?(world, feature), do: feature in of(world)
end
