defmodule TalesForgeWeb.CreationLive.Keep do
  @moduledoc """
  How `TalesForgeWeb.CreationLive` saves its draft: after each line, answer,
  edit and tweak. The first save makes the row and moves the URL to it
  (`push_patch`), later saves update it. If the row is gone (the tale began in
  another tab), the draft goes into a new row, the URL moves to it and the
  player is told. A page that is behind a newer row writes nothing over it
  (`TalesForgeWeb.CreationLive.Save`) and shows the newer row.

  The page's live numbers come from the tweaks
  (`TalesForge.CharacterCreation.Tweaked`); a parked tweak is named under the
  stats.
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [push_patch: 2, put_flash: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForgeWeb.CreationLive.Save

  @new_draft_note "That draft was already used, so your talk continues as a new draft."
  @stale_note "This draft changed in another window, so the page shows the latest."

  @doc "Saves `draft` and shows it; `redo` makes the player's change again on a newer row (see `Save`)."
  @spec store(Socket.t(), map(), Save.redo()) :: Socket.t()
  def store(socket, draft, redo \\ nil) do
    {saved, shown} = Save.put(socket.assigns, draft, redo)
    socket |> assign(shown) |> told(saved, socket.assigns.draft_id)
  end

  @doc "The player's `change` to the page's draft, saved, with itself as the redo; on `:error` nothing."
  @spec change(Socket.t(), (map() -> {:ok, map()} | :error)) :: Socket.t()
  def change(socket, change) do
    case change.(socket.assigns.draft) do
      {:ok, draft} -> store(socket, draft, change)
      _refused -> socket
    end
  end

  defp told(socket, :fresh, _row), do: put_flash(socket, :info, @stale_note)

  defp told(%{assigns: %{draft_id: id}} = socket, :saved, row) when is_binary(id) and row != id do
    socket = if row, do: put_flash(socket, :info, @new_draft_note), else: socket
    push_patch(socket, to: ~p"/new/#{socket.assigns.adventure}/#{id}", replace: true)
  end

  defp told(socket, :saved, _row), do: socket
end
