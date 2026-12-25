defmodule TalesForgeWeb.CreationLive.Premade do
  @moduledoc """
  "Play as <name>" on the creation page: begins the tale with the adventure's
  pre-made player character (#1268).
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_navigate: 2, put_flash: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Premade

  @spec begin(Socket.t(), String.t() | nil) :: Socket.t()
  def begin(socket, owner) do
    %{adventure: adventure, adventure_name: title} = socket.assigns

    case Premade.start(owner, adventure, title) do
      {:ok, session} ->
        socket |> assign(:beginning, true) |> push_navigate(to: ~p"/play/#{session.id}")

      {:error, _reason} ->
        put_flash(socket, :error, "Could not begin the tale. Please try again.")
    end
  end

  @spec not_on_shelf(Socket.t()) :: {:ok, Socket.t()}
  def not_on_shelf(socket) do
    {:ok,
     socket
     |> put_flash(:error, "That tale isn't on the shelf yet.")
     |> push_navigate(to: ~p"/")}
  end
end
