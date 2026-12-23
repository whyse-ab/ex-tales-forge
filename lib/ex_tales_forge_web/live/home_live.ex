defmodule TalesForgeWeb.HomeLive do
  @moduledoc """
  `/`. Signed out: the public front door (`TalesForgeWeb.FrontDoor`), which
  reads nothing from the database and calls no AI. Signed in: the Choose a
  World shelf (`TalesForgeWeb.HomeComponents`), with a returning-player
  bookmark ribbon when the viewer has a resumable tale.
  """

  use TalesForgeWeb, :public_live_view

  import TalesForgeWeb.HomeComponents

  alias TalesForge.Game
  alias TalesForge.World

  @impl true
  def mount(_params, _session, %{assigns: %{viewer: nil}} = socket), do: {:ok, socket}

  def mount(_params, _session, socket) do
    worlds =
      Enum.map(World.worlds(), fn world ->
        {world, length(World.world_adventures(world.id))}
      end)

    {:ok,
     assign(socket,
       page_title: "Tales Forge",
       player: socket.assigns.viewer.label,
       worlds: worlds,
       latest_tale: Game.latest_active_tale(socket.assigns.viewer)
     )}
  end

  @impl true
  def render(%{viewer: nil} = assigns),
    do: ~H"<TalesForgeWeb.FrontDoor.page flash={@flash} />"

  def render(assigns), do: ~H"<.home_page {assigns} />"
end
