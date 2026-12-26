defmodule TalesForge.Characters.Bookmarks do
  @moduledoc """
  The GM passages a player marked (Living Manuscript slice 6): turns and chronicle
  story entries. Only a passage of the character's own game that has GM prose
  may be marked. The excerpt is read from the stored prose when the list is shown.
  """

  import Ecto.Query

  alias TalesForge.Characters.Bookmarks.Passages
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Repo

  @excerpt_chars 120

  @doc "The id of the session's player character row, or nil."
  @spec character_id(Ecto.UUID.t()) :: Ecto.UUID.t() | nil
  def character_id(session_id) do
    GameCharacter
    |> where([c], c.game_session_id == ^session_id and c.controller in ~w(player bot))
    |> order_by([c], asc: c.slug)
    |> limit(1)
    |> select([c], c.id)
    |> Repo.one()
  end

  @spec passage(term()) :: Passages.passage()
  defdelegate passage(id), to: Passages

  @spec passage_id(Passages.passage()) :: String.t() | nil
  defdelegate passage_id(passage), to: Passages

  @spec toggle(Ecto.UUID.t(), term()) ::
          {:ok, :added | :removed, TalesForge.Game.Schemas.Turn.t() | struct()}
          | {:error, :not_found}
  defdelegate toggle(character_id, id), to: Passages

  @spec fetch(Ecto.UUID.t(), term()) ::
          {:ok, TalesForge.Game.Schemas.Turn.t() | struct()} | {:error, :not_found}
  defdelegate fetch(character_id, id), to: Passages

  @spec fetch_marked(Ecto.UUID.t(), term()) ::
          {:ok, TalesForge.Game.Schemas.Turn.t() | struct()} | {:error, :not_found}
  defdelegate fetch_marked(character_id, id), to: Passages

  @spec marked_ids(Ecto.UUID.t()) :: MapSet.t(String.t())
  defdelegate marked_ids(character_id), to: Passages

  @spec list(Ecto.UUID.t()) :: [map()]
  def list(character_id) do
    character_id
    |> Passages.list()
    |> Enum.map(&%{turn_id: &1.turn_id, turn_number: &1.turn_number, excerpt: excerpt(&1.text)})
  end

  @doc """
  The start of a narrative on one line, at most #{@excerpt_chars} characters.

      iex> TalesForge.Characters.Bookmarks.excerpt("Osric  waves\\nyou in.")
      "Osric waves you in."
      iex> String.length(TalesForge.Characters.Bookmarks.excerpt(String.duplicate("a ", 200)))
      121
  """
  @spec excerpt(String.t() | nil) :: String.t()
  def excerpt(text) when is_binary(text) do
    line = text |> String.split() |> Enum.join(" ")

    if String.length(line) > @excerpt_chars,
      do: String.slice(line, 0, @excerpt_chars) <> "…",
      else: line
  end

  def excerpt(_text), do: ""
end
