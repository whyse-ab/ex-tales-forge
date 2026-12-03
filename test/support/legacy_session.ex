defmodule TalesForge.LegacySession do
  @moduledoc """
  A Tin Valley session as an older release made it: the pack materialized with
  the given world `features` (`[]` for a session from before features existed,
  which has no `"features"` key). `GameSessions.create_session/1` always gives
  the current features, so tests that show old sessions keep working build
  them here, with the same steps as `create_session/1`.
  """

  alias TalesForge.Game.Pack
  alias TalesForge.GameCharacter
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.GameSession

  @doc "Creates and seeds a Tin Valley session with `features`."
  @spec create([String.t()]) :: GameSession.t()
  def create(features) do
    {:ok, current} = GameSessions.create_session(%{adventure_id: "tin_valley"})

    world =
      "tin_valley"
      |> Pack.materialize(features)
      |> Map.merge(Map.take(current.world_state, ["game_system", "character"]))

    {:ok, session} =
      %GameSession{}
      |> GameSession.changeset(%{name: "Legacy", status: "active", world_state: world})
      |> Repo.insert()

    :ok = GameCharacter.Seeding.seed_session(session)
    :ok = TalesForge.Fronts.seed_session(session)
    {:ok, session} = GameCharacter.Roster.refresh_session_world_state(session)
    :ok = GameCharacter.Store.seed_session(session, %{})
    {:ok, _} = GameSessions.ensure_scene(session)
    session
  end
end
