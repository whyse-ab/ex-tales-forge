defmodule TalesForgeWeb.PlayLive.BookmarkEvents do
  @moduledoc """
  The play page's bookmark events (Living Manuscript slice 6). What may be
  marked is decided by `TalesForge.Characters`, including
  ownership of the passage's game.
  """

  import Phoenix.LiveView, only: [push_event: 3, stream_insert: 3, put_flash: 3, clear_flash: 2]
  import Phoenix.Component, only: [assign: 3]

  alias TalesForge.Characters
  alias TalesForgeWeb.PlayLive.BookmarkEntry

  @not_saved "The bookmark was not saved."

  @doc "The assigns of a page: the character and its bookmarks."
  @spec init(Ecto.UUID.t()) :: map()
  def init(session_id) do
    {character_id, marked, list} = Characters.bookmarks(session_id)
    %{character_id: character_id, marked: marked, bookmarks: list}
  end

  @doc "The story entries with the marked GM passages flagged."
  @spec mark_entries([map()], MapSet.t()) :: [map()]
  def mark_entries(entries, marked) do
    Enum.map(entries, fn entry ->
      id = entry |> passage_of() |> Characters.passage_id()
      if id && MapSet.member?(marked, id), do: Map.put(entry, :marked, true), else: entry
    end)
  end

  defp passage_of(%{role: "gm", id: id}), do: Characters.passage(id)
  defp passage_of(_entry), do: :none

  @doc "Marks the GM passage of `turn_id`, or unmarks it, and refreshes the list."
  @spec toggle(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def toggle(%{assigns: %{character_id: id}} = socket, turn_id) when is_binary(id) do
    case Characters.toggle_bookmark(id, turn_id) do
      {:ok, state, passage, list} ->
        socket
        |> clear_flash(:error)
        |> assign(:bookmarks, list)
        |> stream_insert(:entries, BookmarkEntry.build(passage, state == :added))

      {:error, :not_found} ->
        put_flash(socket, :error, @not_saved)
    end
  end

  def toggle(socket, _turn_id), do: put_flash(socket, :error, @not_saved)

  @doc """
  Brings a marked passage into view. Its entry is put into the story stream
  first (in place when it is there), so the jump also works for a turn the
  page has not loaded.
  """
  @spec jump(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def jump(%{assigns: %{character_id: id}} = socket, turn_id) when is_binary(id) do
    case Characters.bookmark(id, turn_id) do
      {:ok, passage} ->
        entry = BookmarkEntry.build(passage, true)

        socket
        |> stream_insert(:entries, entry)
        |> push_event("ms:jump", %{id: "entries-" <> entry.id})

      {:error, :not_found} ->
        socket
    end
  end

  def jump(socket, _turn_id), do: socket
end
