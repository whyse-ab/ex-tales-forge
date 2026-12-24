defmodule TalesForgeWeb.CreationLive.Unsaved do
  @moduledoc """
  What the creation page does when a change of the player's cannot be saved
  (`TalesForgeWeb.CreationLive.Save`): the page shows the newer row, the
  player's words go back where they typed them, and a plain note says that
  nothing was saved. The box is never cleared behind a generic flash.

  A change is kept with these options (`TalesForgeWeb.CreationLive.Keep`):
  `:redo` makes it again on a newer row, `:restore` puts the words back, and
  `:back` says where they went.
  """
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [put_flash: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.Turn

  @note "Not saved: this character sheet changed in another tab, so the page shows the latest."

  @doc "The options of a line (`text`) the player sent."
  @spec line(String.t()) :: keyword()
  def line(text) do
    [
      redo: &Turn.said(&1, text),
      restore: &assign(&1, :line, text),
      back: "Your words are back in the box."
    ]
  end

  @doc "The options of the text the player wrote in the form of part `key`."
  @spec part(String.t(), String.t()) :: keyword()
  def part(key, text),
    do: [restore: &open(&1, key, text), back: "Your words are back in the form."]

  @doc "The form of part `key` (or none), with the player's `text` in it when it was not saved."
  @spec open(Socket.t(), String.t() | nil, String.t() | nil) :: Socket.t()
  def open(socket, key, text), do: socket |> assign(:editing, key) |> assign(:edit_text, text)

  @doc "The plain note, and the words back, when `saved` is `:unsaved`; otherwise the socket as it is."
  @spec tell(Socket.t(), atom(), keyword()) :: Socket.t()
  def tell(socket, :unsaved, opts) do
    back = opts[:back] || "Please make that change again."
    restore = opts[:restore] || (& &1)
    socket |> put_flash(:error, "#{@note} #{back}") |> restore.()
  end

  def tell(socket, _saved, _opts), do: socket
end
