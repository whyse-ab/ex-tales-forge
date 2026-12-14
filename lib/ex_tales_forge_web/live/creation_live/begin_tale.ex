defmodule TalesForgeWeb.CreationLive.BeginTale do
  @moduledoc """
  "Begin the tale" for `TalesForgeWeb.CreationLive`: the session and the game
  page, or a note.

  The draft's row is taken only while it still has the stamp the page last saw
  (`TalesForge.Characters.Creation.Begin.run/3`): when another window saved
  meanwhile, no session is made, and the page shows that newer row and says so,
  so the player begins from what is there now. It runs after the fill of the
  blank text parts (`TalesForgeWeb.CreationLive.FillOnBegin`), which is the
  first click.
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 2, assign: 3]
  import Phoenix.LiveView, only: [push_navigate: 2, put_flash: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.Begin
  alias TalesForgeWeb.CreationLive.Shown

  @changed "This draft changed in another window, so the tale has not begun. The page shows the latest; begin again when it is right."

  @doc "Begin the tale from the page's draft, or say why not."
  @spec run(Socket.t()) :: Socket.t()
  def run(socket) do
    %{owner: owner, draft_id: id, saved_at: seen, draft: draft, adventure_name: title} =
      socket.assigns

    case Begin.run({owner, id, seen}, draft, title) do
      {:ok, session} ->
        socket |> assign(:beginning, true) |> push_navigate(to: ~p"/play/#{session.id}")

      {:error, :stale} ->
        socket |> assign(:begin_after, false) |> refresh()

      {:error, _reason} ->
        socket
        |> assign(:begin_after, false)
        |> put_flash(:error, "Could not begin the tale. Please try again.")
    end
  end

  # The page's row as it is now, with the note; a row that is gone leaves the page as it is.
  defp refresh(socket) do
    case Shown.latest(socket.assigns) do
      {:ok, shown} -> socket |> assign(shown) |> put_flash(:info, @changed)
      :error -> socket
    end
  end
end
