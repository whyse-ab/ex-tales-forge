defmodule TalesForge.Game.Chronicle.Strangers do
  @moduledoc """
  The people of a session that the player character does not know by name
  (#1023), by slug, for the GM context and the play page
  (`TalesForge.Game.Chronicle.Names.strangers/2`).
  """

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Repo

  @doc "The strangers of the session `session_id`, by slug. A person that a test seeded by slug keeps that slug."
  @spec of(Ecto.UUID.t()) :: %{String.t() => Names.stranger()}
  def of(session_id) do
    slugs =
      Map.new(
        Repo.all(
          from c in GameCharacter, where: c.game_session_id == ^session_id, select: {c.id, c.slug}
        )
      )

    session_id
    |> Chronicle.load()
    |> Names.strangers(Cast.player(session_id))
    |> Map.new(fn {id, stranger} -> {Map.get(slugs, id, id), stranger} end)
  end
end
