defmodule TalesForgeWeb.CreationLive.Premade do
  @moduledoc """
  "Play as <name>" on the creation page: begins the tale with the adventure's
  pre-made player character (#1268).
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_navigate: 2, put_flash: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Game

  @spec begin(Socket.t(), String.t() | nil) :: Socket.t()
  def begin(%{assigns: %{premade: %{"name" => name}}} = socket, owner) when is_binary(name) do
    %{adventure: adventure, adventure_name: title} = socket.assigns

    attrs = %{owner: owner, adventure_id: adventure, name: "#{title} · #{name}"}

    case Game.create_session(attrs) do
      {:ok, session} ->
        socket |> assign(:beginning, true) |> push_navigate(to: ~p"/play/#{session.id}")

      {:error, _reason} ->
        failed(socket)
    end
  end

  def begin(socket, _owner), do: failed(socket)

  defp failed(socket),
    do: put_flash(socket, :error, "Could not begin the tale. Please try again.")
end
