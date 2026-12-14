defmodule TalesForgeWeb.CreationLive.Struck do
  @moduledoc """
  The struck-through values on the creation page (`:struck`, part key to the
  value it held): after the player changes or clears a part in place, the old
  value stays on the page, struck through, until the GM's next line
  (`TalesForgeWeb.CreationLive.Talk.answered/2`). No timer. Two changes before
  that line keep the first value, and a value the part holds again is not
  shown struck (`TalesForgeWeb.CreationPage`). It lives only on the socket,
  not on the stored draft, so a reload clears it.
  """
  import Phoenix.Component, only: [assign: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.Parts

  @doc "`socket` with nothing struck."
  @spec clear(Socket.t()) :: Socket.t()
  def clear(socket), do: assign(socket, :struck, %{})

  @doc "`socket` with `before` (the part `key` held) struck when the page's draft no longer holds it."
  @spec note(Socket.t(), String.t(), Parts.Part.t() | nil) :: Socket.t()
  def note(socket, _key, nil), do: socket

  def note(socket, key, %{value: value}) do
    if Parts.value(socket.assigns.draft.parts, key) == value,
      do: socket,
      else: assign(socket, :struck, Map.put_new(socket.assigns.struck, key, value))
  end
end
