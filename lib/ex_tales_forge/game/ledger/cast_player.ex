defmodule TalesForge.Game.Ledger.Cast.Player do
  @moduledoc """
  The ledger id of the player character, found from the ledger rows and the
  slug on its sheet (#930). `TalesForge.Game.Ledger.Cast.put_goods/2` uses it
  to read the sheet from rows, with no read of the ledger from the database.
  """

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Repo

  @doc """
  The ledger id of the player character with the slug `slug`: the slug
  itself on a ledger that tests seeded, else its character row id.
  """
  @spec of([Facts.row()], String.t() | nil) :: String.t() | nil
  def of(rows, slug) do
    ids = Facts.people(rows)
    uuids = for id <- ids, match?({:ok, _}, Ecto.UUID.cast(id)), do: id

    if slug in ids do
      slug
    else
      Repo.one(
        from c in GameCharacter,
          where: c.id in ^uuids and c.slug == ^slug and c.controller in ~w(player bot),
          select: c.id
      )
    end
  end
end
