defmodule TalesForgeWeb.CreationLive.Edits do
  @moduledoc """
  The in-place edits on the creation page (`TalesForgeWeb.CreationPage`) for
  `TalesForgeWeb.CreationLive`: `edit_part` opens the form of one part,
  `cancel_edit` closes it, and `save_part` writes the player's text or pick
  and saves the draft (`TalesForgeWeb.CreationLive.PartSave`). Edits work
  while the GM is thinking: its answer cannot replace a part the player set
  (`TalesForgeWeb.CreationLive.Queue.merge/3`).
  """
  alias Phoenix.LiveView.Socket
  alias TalesForgeWeb.CreationLive.{PartSave, Unsaved}

  @doc "The events this module handles."
  @spec events() :: [String.t()]
  def events, do: ~w(edit_part cancel_edit save_part)

  @doc "`socket` after the edit event."
  @spec handle(String.t(), map(), Socket.t()) :: Socket.t()
  def handle("edit_part", %{"key" => key}, socket), do: Unsaved.open(socket, key, nil)

  def handle("save_part", %{"key" => key, "text" => text}, socket),
    do: PartSave.run(socket, key, text)

  def handle(_event, _params, socket), do: Unsaved.open(socket, nil, nil)
end
