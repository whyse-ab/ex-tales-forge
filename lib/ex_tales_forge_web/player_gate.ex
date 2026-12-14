defmodule TalesForgeWeb.PlayerGate do
  @moduledoc """
  The LiveView gate of the play pages (`on_mount
  {TalesForgeWeb.AdminLive.Hooks, :require_player}` in each play LiveView). It lets in a
  viewer (`TalesForge.Accounts.PlayerAuth`): a team member, an admitted X player or a
  reviewer, and assigns `:viewer`. Anyone else goes to `/sign-in`.

  A team member also goes through `TalesForgeWeb.LiveAuth` (online mark,
  `:admin_email`). A player or a reviewer gets `:admin_email` nil, so no
  Admin link shows.
  """

  import Phoenix.Component, only: [assign: 2, assign: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Accounts.PlayerAuth
  alias TalesForge.Turn.Tales.Viewer
  alias TalesForgeWeb.LiveAuth

  @doc "Continues with `:viewer` assigned, or halts with a redirect to `/sign-in`."
  @spec require(map(), Socket.t()) :: {:cont | :halt, Socket.t()}
  def require(session, socket) do
    case PlayerAuth.viewer(session) do
      nil ->
        {:halt, Phoenix.LiveView.redirect(socket, to: "/sign-in")}

      %Viewer{team?: true} = viewer ->
        LiveAuth.on_mount(:default, %{}, session, assign(socket, :viewer, viewer))

      viewer ->
        {:cont, assign(socket, viewer: viewer, admin_email: nil, admin_github_login: nil)}
    end
  end

  @doc "Assigns `:viewer`, or nil when nobody is signed in (the public pages)."
  @spec assign_viewer(Socket.t(), map()) :: Socket.t()
  def assign_viewer(socket, session), do: assign(socket, :viewer, PlayerAuth.viewer(session))
end
