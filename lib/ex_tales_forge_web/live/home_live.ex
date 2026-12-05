defmodule TalesForgeWeb.HomeLive do
  @moduledoc """
  The signed-in home: the offered adventures, and "Your tales" (the viewer's
  sessions and unfinished characters, `TalesForge.Tales`). A tale starts with a
  created character (`TalesForgeWeb.CreationLive`) or at once as Elara (quick
  start).
  """

  use TalesForgeWeb, :live_view

  import TalesForgeWeb.HomeComponents

  alias TalesForge.Game.Adventures
  alias TalesForge.Tales

  @impl true
  def mount(_params, _session, socket) do
    player = socket.assigns[:admin_github_login] || socket.assigns.admin_email

    {:ok,
     socket
     |> assign(:page_title, "Tales Forge")
     |> assign(:player, player)
     |> assign(:adventures, Adventures.offered())
     |> assign(:tales, Tales.for_team_member(player))}
  end

  @impl true
  def handle_event("new_session", %{"adventure" => adventure}, socket) do
    case Tales.quick_start(adventure) do
      {:ok, id} -> {:noreply, push_navigate(socket, to: ~p"/play/#{id}")}
      :error -> {:noreply, put_flash(socket, :error, "Could not start a new session.")}
    end
  end

  @impl true
  def render(assigns), do: ~H"<.home_page {assigns} />"
end
