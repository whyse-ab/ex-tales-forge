defmodule TalesForge.Game.Chronicle.Start.Known do
  @moduledoc """
  The names that the player character knows at the start of a tale (#1023):
  one `knows` fact for each NPC slug in `known_at_start` of the pack's
  `adventure.md`. A pack with no `known_at_start` gives no fact.
  """

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo

  @doc "The `knows` facts of the session `session_id` at the start, from `known_at_start` of its world state."
  @spec facts(Ecto.UUID.t()) :: [map()]
  def facts(session_id) do
    world =
      Repo.one(from s in GameSession, where: s.id == ^session_id, select: s.world_state) || %{}

    case List.wrap(world["known_at_start"]) do
      [] -> []
      slugs -> of(characters(session_id), slugs)
    end
  end

  @doc "One `knows` fact for each player character and each of `characters` with a slug in `slugs`."
  @spec of([%{id: String.t(), slug: String.t(), player?: boolean()}], [String.t()]) :: [map()]
  def of(characters, slugs) do
    for %{player?: true, id: who} <- characters,
        %{slug: slug, id: person} <- characters,
        slug in slugs,
        do: %{"fact" => "knows", "who" => who, "person" => person}
  end

  defp characters(session_id) do
    Repo.all(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id,
        select: %{id: c.id, slug: c.slug, player?: c.controller in ~w(player bot)}
    )
  end
end
