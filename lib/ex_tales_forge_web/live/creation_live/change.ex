defmodule TalesForgeWeb.CreationLive.Change do
  @moduledoc """
  A change the player makes to the creation page's draft (an edit, a tweak):
  made on the draft the page shows, then saved with itself as the redo, so a
  save that is behind a newer row makes it again there
  (`TalesForgeWeb.CreationLive.Save`). A change the draft refuses is not made.
  """
  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.Draft
  alias TalesForgeWeb.CreationLive.Keep

  @doc """
  The player's `change` to the page's draft, saved. `opts` as
  `TalesForgeWeb.CreationLive.Keep.try_store/3` (`:restore`, `:back`). On
  `:error` the socket as it is.
  """
  @spec make(Socket.t(), (Draft.t() -> {:ok, Draft.t()} | :error), keyword()) :: Socket.t()
  def make(socket, change, opts \\ []) do
    case change.(socket.assigns.draft) do
      {:ok, draft} -> Keep.store(socket, draft, [redo: change] ++ opts)
      _refused -> socket
    end
  end
end
