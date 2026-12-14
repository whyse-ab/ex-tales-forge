defmodule TalesForgeWeb.CreationLive.PartSave do
  @moduledoc """
  The `save_part` event of the creation page (`TalesForgeWeb.CreationLive.Edits`):
  the player's text for one part, from the in-place form or a picker, written
  with `TalesForge.Characters.Creation.Edit.put/3` and saved
  (`TalesForgeWeb.CreationLive.Change`). Blank text clears the part. The value
  it replaced stays struck through until the GM's next line
  (`TalesForgeWeb.CreationLive.Struck`).
  """
  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.Edit
  alias TalesForgeWeb.CreationLive.{Change, Struck, Unsaved}

  @doc "`socket` after the player saved `text` for the part `key`."
  @spec run(Socket.t(), String.t(), String.t()) :: Socket.t()
  def run(socket, key, text) do
    before = socket.assigns.draft.parts[key]

    socket
    |> Unsaved.open(nil, nil)
    |> Change.make(&Edit.put(&1, key, text), Unsaved.part(key, text))
    |> Struck.note(key, before)
  end
end
