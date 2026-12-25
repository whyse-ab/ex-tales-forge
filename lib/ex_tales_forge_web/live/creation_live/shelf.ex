defmodule TalesForgeWeb.CreationLive.Shelf do
  @moduledoc "The creation URL of an adventure that is not on the shelf: back to the home shelf."
  use TalesForgeWeb, :verified_routes

  import Phoenix.LiveView, only: [push_navigate: 2, put_flash: 3]

  alias Phoenix.LiveView.Socket

  @spec not_on_shelf(Socket.t()) :: {:ok, Socket.t()}
  def not_on_shelf(socket) do
    {:ok,
     socket
     |> put_flash(:error, "That tale isn't on the shelf yet.")
     |> push_navigate(to: ~p"/")}
  end
end
