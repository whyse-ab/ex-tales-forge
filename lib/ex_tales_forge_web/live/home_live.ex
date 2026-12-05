defmodule TalesForgeWeb.HomeLive do
  @moduledoc """
  `/`. Signed out: the public front door (`TalesForgeWeb.FrontDoor`), which
  reads nothing from the database and calls no AI. Signed in: the home with
  the offered adventures and "Your tales" (the viewer's sessions and
  unfinished characters, `TalesForge.Tales`). A tale starts with a created
  character (`TalesForgeWeb.CreationLive`) or at once as Elara (quick start).
  """

  use TalesForgeWeb, :public_live_view

  import TalesForgeWeb.HomeComponents

  alias TalesForge.AdminAuth
  alias TalesForge.Game.Adventures
  alias TalesForge.Tales

  @impl true
  def mount(_params, _session, %{assigns: %{admin_email: nil}} = socket), do: {:ok, socket}

  def mount(_params, session, socket) do
    player = session[AdminAuth.github_login_key()] || socket.assigns.admin_email

    {:ok,
     assign(socket,
       page_title: "Tales Forge",
       player: player,
       adventures: Adventures.offered(),
       tales: Tales.for_team_member(player)
     )}
  end

  # Only a signed-in team member starts a tale. The front door has no button
  # for it, and a hand-made event from a visitor's socket does nothing.
  @impl true
  def handle_event("new_session", _params, %{assigns: %{admin_email: nil}} = socket),
    do: {:noreply, socket}

  def handle_event("new_session", %{"adventure" => adventure}, socket) do
    case Tales.quick_start(adventure) do
      {:ok, id} -> {:noreply, push_navigate(socket, to: ~p"/play/#{id}")}
      :error -> {:noreply, put_flash(socket, :error, "Could not start a new session.")}
    end
  end

  @impl true
  def render(%{admin_email: nil} = assigns),
    do: ~H"<TalesForgeWeb.FrontDoor.page flash={@flash} />"

  def render(assigns), do: ~H"<.home_page {assigns} />"
end
