defmodule TalesForgeWeb.CreationLive.Keep do
  @moduledoc """
  How `TalesForgeWeb.CreationLive` saves its draft: after each line, answer
  and tweak. The first save makes the row and moves the URL to it
  (`push_patch`), later saves update it. If the row is gone (the tale began in
  another tab), the draft goes into a new row, the URL moves to it and the
  player is told.

  The draft is saved with only the player's tweaks that still hold
  (`TalesForge.CharacterCreation.Tweaked`), and its live numbers go to the
  slip; a dropped tweak is named under the stats.
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_patch: 2, put_flash: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation.Tweaked
  alias TalesForge.CharacterDrafts
  alias TalesForgeWeb.CreationSheetStats

  @new_draft_note "That draft was already used, so your talk continues as a new draft."

  @doc "Saves `draft` and shows it (see the moduledoc)."
  @spec store(Socket.t(), map()) :: Socket.t()
  def store(socket, draft) do
    %{owner: owner, draft_id: row} = socket.assigns
    {draft, sheet, dropped} = Tweaked.settle(draft)
    {:ok, id} = CharacterDrafts.save(owner, row, draft)

    socket
    |> assign(:draft, draft)
    |> assign(:sheet, sheet)
    |> assign(:tweak_note, CreationSheetStats.dropped_note(dropped))
    |> assign(:conversation, draft.conversation)
    |> assign(:draft_id, id)
    |> assign(:resume_id, nil)
    |> patch_to_row(row, id)
  end

  defp patch_to_row(socket, row, id) when is_binary(id) and row != id do
    socket = if row, do: put_flash(socket, :info, @new_draft_note), else: socket
    push_patch(socket, to: ~p"/new/#{socket.assigns.adventure}/#{id}", replace: true)
  end

  defp patch_to_row(socket, _row, _id), do: socket
end
