defmodule TalesForgeWeb.CreationLive.Edits do
  @moduledoc """
  The in-place edits on the creation page (`TalesForgeWeb.CreationPage`) for
  `TalesForgeWeb.CreationLive`: `edit_part` opens the form of one part,
  `cancel_edit` closes it, and `save_part` writes the player's text with
  `TalesForge.CharacterCreation.Edit.put/3` (through `Parts.put/3`, the only
  writer) and saves the draft (`TalesForgeWeb.CreationLive.Keep`). Nothing
  changes while the GM is thinking: its answer would be written over the edit.
  """
  import Phoenix.Component, only: [assign: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation.Edit
  alias TalesForgeWeb.CreationLive.Keep

  @doc "The events this module handles."
  @spec events() :: [String.t()]
  def events, do: ~w(edit_part cancel_edit save_part)

  @doc "`socket` after the edit event."
  @spec handle(String.t(), map(), Socket.t()) :: Socket.t()
  def handle(_event, _params, %{assigns: %{thinking: true}} = socket), do: socket
  def handle("edit_part", %{"key" => key}, socket), do: assign(socket, :editing, key)

  def handle("save_part", %{"key" => key, "text" => text}, socket) do
    draft = %{socket.assigns.draft | conversation: socket.assigns.conversation}

    case Edit.put(draft, key, text) do
      {:ok, draft} -> socket |> assign(:editing, nil) |> Keep.store(draft)
      {:error, _reason} -> assign(socket, :editing, nil)
    end
  end

  def handle(_event, _params, socket), do: assign(socket, :editing, nil)
end
