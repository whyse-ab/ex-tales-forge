defmodule TalesForgeWeb.Plugs.RequirePlayer do
  @moduledoc """
  The gate of the play pages (the `:player` pipeline): lets a request through
  for a viewer (`TalesForge.Accounts.PlayerAuth`: a team member, an admitted X player
  or a reviewer) and assigns `:viewer`. Anyone else goes to `/sign-in`, and
  for a GET the path is remembered so the sign-in returns there, the same as
  `TalesForgeWeb.Plugs.RequireTeamMember`.
  """

  @behaviour Plug

  import Plug.Conn
  import Phoenix.Controller, only: [current_path: 1, redirect: 2]

  alias TalesForge.Accounts.PlayerAuth
  alias TalesForgeWeb.Plugs.RequireTeamMember

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    case PlayerAuth.viewer(conn) do
      nil -> conn |> remember_path() |> redirect(to: RequireTeamMember.login_path(conn)) |> halt()
      viewer -> assign(conn, :viewer, viewer)
    end
  end

  defp remember_path(%Plug.Conn{method: "GET"} = conn),
    do: put_session(conn, "admin_return_to", current_path(conn))

  defp remember_path(conn), do: conn
end
