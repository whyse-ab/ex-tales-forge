defmodule TalesForgeWeb.SignInLive do
  @moduledoc """
  The sign-in card (`TalesForgeWeb.SignInCard`): X for players, GitHub for
  the team, and the reviewer code. Players reach it at `/sign-in` from the
  front door and the play pages; the admin pages send to `/admin/login`. A
  `?return_to=` path (same-origin only) is passed on, so the sign-in lands on
  the page that was asked for. A signed-in visitor goes on at once.
  """

  use TalesForgeWeb, :public_live_view

  alias TalesForge.Accounts.AdminAuth
  alias TalesForgeWeb.SignInCard

  @impl true
  def mount(params, _session, socket) do
    return_to = AdminAuth.safe_return_to(params["return_to"])
    action = socket.assigns.live_action

    if signed_in?(action, socket.assigns) do
      {:ok, push_navigate(socket, to: return_to || SignInCard.home(action))}
    else
      {:ok, assign(socket, SignInCard.options(action, return_to))}
    end
  end

  # The admin card goes on only for a team member, so a signed-in player
  # does not loop between /admin and /admin/login.
  defp signed_in?(:admin, assigns), do: assigns[:admin_email] != nil
  defp signed_in?(_action, assigns), do: assigns[:viewer] != nil

  @impl true
  def render(assigns), do: ~H"<SignInCard.card {assigns} />"
end
