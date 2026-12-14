defmodule TalesForgeWeb.WaitlistLive do
  @moduledoc """
  `/waitlist`: the page for an X player who is on the waitlist. An admin
  approves the player on `/admin/play/players`, or an admit rule matches at
  the next sign-in. An admitted viewer goes home; a visitor without an X
  player in the session goes to `/sign-in`.
  """

  use TalesForgeWeb, :public_live_view

  alias TalesForge.Accounts.PlayerAuth
  alias TalesForge.Accounts.Players
  alias TalesForge.Accounts.Players.Player

  @impl true
  def mount(_params, session, socket) do
    case {socket.assigns.viewer, Players.get(session[PlayerAuth.player_key()])} do
      {nil, %Player{status: "waitlisted"} = player} ->
        {:ok, assign(socket, page_title: "On the waitlist", player: player)}

      {nil, _no_player} ->
        {:ok, push_navigate(socket, to: ~p"/sign-in")}

      {_viewer, _player} ->
        {:ok, push_navigate(socket, to: ~p"/")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="ui-manuscript ms-signin">
      <main id="waitlist" class="ms-signin-card">
        <a href={~p"/"} class="ms-signin-brand">Tales Forge</a>
        <h1>You're on the list</h1>
        <p>Thank you, @{@player.x_username}. Tales Forge opens to a few players at a time.</p>
        <p>The team lets you in soon. Sign in with X again later, and the road opens.</p>
        <.link
          href={~p"/admin/logout"}
          method="delete"
          id="waitlist-sign-out"
          class="ms-signin-back"
        >
          Sign out
        </.link>
      </main>
    </div>
    <Layouts.flash_group flash={@flash} />
    """
  end
end
