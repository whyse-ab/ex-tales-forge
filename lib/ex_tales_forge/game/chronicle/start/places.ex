defmodule TalesForge.Game.Chronicle.Start.Places do
  @moduledoc """
  The places of the session's world on the chronicle (#947, decision 0037):
  one `place` fact for each place, and one `features` fact with the world's
  features. `/go` reads them back as a world map
  (`TalesForge.Game.Chronicle.Facts.world/1`).
  """

  import Ecto.Query

  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo
  alias TalesForge.World

  # The keys of a place that the movement and travel rules read, the
  # containers that `Start.Containers.room/1` books, the occupation that
  # keeps the place (`keeper`, #1010), and the appearances of its fixtures
  # and containers that `/look` reads (#1022).
  @place_keys ~w(name aliases exits parent door checkpoint at scale cell_m fixtures containers keeper
                 appearances)

  @doc """
  The places of the session's world on the chronicle (#947): one `place` fact
  for each place, and one `features` fact with the world's features. `/go`
  reads them back as a world map (`Facts.world/1`).
  """
  @spec facts(Ecto.UUID.t()) :: [map()]
  def facts(session_id) do
    world =
      Repo.one(from s in GameSession, where: s.id == ^session_id, select: s.world_state) || %{}

    of(world)
  end

  @doc "The `place` facts and the `features` fact of the world state `world`."
  @spec of(map()) :: [map()]
  def of(world) do
    places =
      world
      |> Movement.places()
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(fn {id, location} ->
        location
        |> Map.take(@place_keys)
        |> Map.merge(%{"fact" => "place", "id" => id})
        |> appearance(location)
      end)

    [%{"fact" => "features", "features" => World.features(world)} | places]
  end

  # The appearance of a place is its `appearance`, else its blurb (#1022).
  defp appearance(fact, location) do
    case location["appearance"] || location["blurb"] do
      text when text in [nil, ""] -> fact
      text -> Map.put(fact, "appearance", text)
    end
  end
end
