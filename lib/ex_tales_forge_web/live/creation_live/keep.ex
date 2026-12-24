defmodule TalesForgeWeb.CreationLive.Keep do
  @moduledoc """
  How `TalesForgeWeb.CreationLive` saves its draft: after each line, answer,
  edit and tweak. The first save makes the row and moves the URL to it
  (`push_patch`), later saves update it. If the row is gone (the tale began in
  another tab), the draft goes into a new row, the URL moves to it and the
  player is told. A page that is behind a newer row writes nothing over it
  (`TalesForgeWeb.CreationLive.Save`) and shows the newer row.

  The page's live numbers come from the tweaks
  (`TalesForge.Characters.Creation.Tweaked`); a parked tweak is named under the
  stats.
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [push_patch: 2, put_flash: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.Draft
  alias TalesForgeWeb.CreationLive.{Save, Unsaved}

  @new_draft_note "That character sheet was already used, so your talk continues on a new one."
  @stale_note "This character sheet changed in another tab, so the page shows the latest."

  @doc "Saves `draft` and shows it; see `try_store/3`."
  @spec store(Socket.t(), Draft.t(), keyword()) :: Socket.t()
  def store(socket, draft, opts \\ []), do: elem(try_store(socket, draft, opts), 1)

  @doc """
  Saves `draft` and shows it, with how it went (`Save.put/3`). Options
  (`TalesForgeWeb.CreationLive.Unsaved`): `:redo` makes the player's change
  again on a newer row; `:restore` and `:back` give the player's words back
  when it still could not be saved (`:unsaved`).
  """
  @spec try_store(Socket.t(), Draft.t(), keyword()) :: {:saved | :fresh | :unsaved, Socket.t()}
  def try_store(socket, draft, opts \\ []) do
    {saved, shown} = Save.put(socket.assigns, draft, opts[:redo])
    socket = socket |> assign(shown) |> told(saved, socket.assigns.draft_id)
    {saved, Unsaved.tell(socket, saved, opts)}
  end

  defp told(socket, :fresh, _row), do: put_flash(socket, :info, @stale_note)
  defp told(socket, :unsaved, _row), do: socket

  defp told(%{assigns: %{draft_id: id}} = socket, :saved, row) when is_binary(id) and row != id do
    socket = if row, do: put_flash(socket, :info, @new_draft_note), else: socket
    push_patch(socket, to: ~p"/new/#{socket.assigns.adventure}/#{id}", replace: true)
  end

  defp told(socket, :saved, _row), do: socket
end
