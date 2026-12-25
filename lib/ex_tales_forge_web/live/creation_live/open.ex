defmodule TalesForgeWeb.CreationLive.Open do
  @moduledoc "The last steps of opening the creation page, once its draft is loaded."
  import Phoenix.Component, only: [assign: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForgeWeb.CreationLive.{Struck, Talk}

  @spec page(Socket.t(), String.t()) :: Socket.t()
  def page(socket, adventure_id) do
    socket
    |> Struck.clear()
    |> Talk.resume()
    |> assign(:premade, TalesForge.Characters.Premade.fetch(adventure_id))
  end
end
