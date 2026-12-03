defmodule TalesForgeWeb.PlayLive.BookmarkEvents do
  @moduledoc """
  The play page's bookmark events (Living Manuscript slice 6). Each one checks
  the same per-player skin gate as the render, `socket.assigns.ui_manuscript`
  (from `TalesForge.UiManuscript`), on the server: with the skin off the event
  does nothing and writes nothing, whatever the browser sends. What may be
  marked is decided by `TalesForge.GameCharacter.Bookmarks`.
  """

  import Phoenix.LiveView, only: [push_event: 3, stream_insert: 3]
  import Phoenix.Component, only: [assign: 3]

  alias TalesForge.GameCharacter.Bookmarks
  alias TalesForge.GameSessions

  @doc "The assigns of a page: the character and its bookmarks, or nothing with the skin off."
  @spec init(boolean(), Ecto.UUID.t()) :: map()
  def init(true, session_id) do
    character_id = Bookmarks.character_id(session_id)
    marked = if character_id, do: Bookmarks.marked_ids(character_id), else: MapSet.new()
    list = if character_id, do: Bookmarks.list(character_id), else: []
    %{character_id: character_id, marked: marked, bookmarks: list}
  end

  def init(false, _session_id), do: %{character_id: nil, marked: MapSet.new(), bookmarks: []}

  @doc "The story entries with the marked GM passages flagged."
  @spec mark_entries([map()], MapSet.t()) :: [map()]
  def mark_entries(entries, marked) do
    Enum.map(entries, fn entry ->
      if MapSet.member?(marked, turn_id(entry)), do: Map.put(entry, :marked, true), else: entry
    end)
  end

  defp turn_id(%{role: "gm", id: id}) when is_binary(id), do: String.replace_suffix(id, "-gm", "")
  defp turn_id(_entry), do: nil

  @doc "Marks the GM passage of `turn_id`, or unmarks it, and refreshes the list."
  @spec toggle(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def toggle(%{assigns: %{ui_manuscript: true, character_id: id}} = socket, turn_id)
      when is_binary(id) do
    case Bookmarks.toggle(id, turn_id) do
      {:ok, state, turn} ->
        socket
        |> assign(:bookmarks, Bookmarks.list(id))
        |> stream_insert(:entries, entry(turn, state == :added))

      {:error, :not_found} ->
        socket
    end
  end

  def toggle(socket, _turn_id), do: socket

  @doc """
  Brings a marked passage into view. Its entry is put into the story stream
  first (in place when it is there), so the jump also works for a turn the
  page has not loaded.
  """
  @spec jump(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def jump(%{assigns: %{ui_manuscript: true, character_id: id}} = socket, turn_id)
      when is_binary(id) do
    case Bookmarks.fetch_marked(id, turn_id) do
      {:ok, turn} ->
        entry = entry(turn, true)

        socket
        |> stream_insert(:entries, entry)
        |> push_event("ms:jump", %{id: "entries-" <> entry.id})

      {:error, :not_found} ->
        socket
    end
  end

  def jump(socket, _turn_id), do: socket

  defp entry(turn, marked?), do: turn |> GameSessions.gm_entry() |> Map.put(:marked, marked?)
end
