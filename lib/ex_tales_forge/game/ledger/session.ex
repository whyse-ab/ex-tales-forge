defmodule TalesForge.Game.Ledger.Session do
  @moduledoc """
  The session's characters for hooks (#899): the player character, and the
  slug and ledger id of a character. A ledger that tests seeded names its
  people by slug.
  """

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Repo

  @doc "The ledger id of the session's player character: its row id, or nil."
  @spec player(Ecto.UUID.t()) :: Ecto.UUID.t() | nil
  def player(session_id) do
    Repo.one(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id and c.controller in ~w(player bot),
        order_by: [asc: c.slug],
        limit: 1,
        select: c.id
    )
  end

  @doc "The slug of the character `id` of the session, or nil."
  @spec slug(Ecto.UUID.t(), String.t() | nil) :: String.t() | nil
  def slug(_session_id, nil), do: nil

  def slug(session_id, id) do
    case Ecto.UUID.cast(id) do
      {:ok, _uuid} -> stored_slug(session_id, id)
      :error -> id
    end
  end

  defp stored_slug(session_id, id) do
    Repo.one(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id and c.id == ^id,
        select: c.slug
    )
  end

  @doc "The ledger id of the character `slug` of the session, or nil."
  @spec id(Ecto.UUID.t(), String.t()) :: Ecto.UUID.t() | nil
  def id(session_id, slug) do
    Repo.one(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id and c.slug == ^slug,
        select: c.id
    )
  end
end
