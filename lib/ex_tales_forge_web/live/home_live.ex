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
  alias TalesForge.GameSessions
  alias TalesForge.Tales
  alias TalesForge.Tales.Viewer

  @impl true
  def mount(_params, _session, socket) do
    player = socket.assigns[:admin_github_login] || socket.assigns.admin_email
    viewer = %Viewer{owner: player, team?: true}

    {:ok,
     socket
     |> assign(:page_title, "Tales Forge")
     |> assign(:player, player)
     |> assign(:adventures, Adventures.offered())
     |> assign(:tales, Tales.list(viewer))
     |> assign(:now, DateTime.utc_now())
     |> assign(:older, false)}
  end

  @impl true
  def handle_event("show_older", _params, socket), do: {:noreply, assign(socket, :older, true)}

  def handle_event("new_session", %{"adventure" => adventure}, socket) do
    with {:ok, %Adventures{id: adventure_id}} <- Adventures.fetch(adventure),
         {:ok, session} <- GameSessions.create_session(%{adventure_id: adventure_id}) do
      {:noreply, push_navigate(socket, to: ~p"/play/#{session.id}")}
    else
      _ -> {:noreply, put_flash(socket, :error, "Could not start a new session.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.home_page
      flash={@flash}
      admin_email={@admin_email}
      player={@player}
      adventures={@adventures}
      tales={@tales}
      now={@now}
      older={@older}
    />
    """
  end
end
