defmodule TalesForgeWeb.Plugs.RequireTeamMember do
  @moduledoc """
  The router's default gate (the `:browser` pipeline): lets a request through
  only for a signed-in, still active member of the ADMIN_GITHUB_TEAM GitHub team
  (`TalesForge.Accounts.AdminAuth.current_email/1`) and assigns `:admin_email`. Anyone
  else is redirected to the sign-in card (`/admin/login` for `/admin/*`,
  `/sign-in` for the rest); for a GET the path and query are
  remembered (in the session and as `?return_to=`, same-origin only,
  `TalesForge.Accounts.AdminAuth.safe_return_to/1`) so the sign-in returns there.
  """

  @behaviour Plug

  import Plug.Conn
  import Phoenix.Controller

  alias TalesForge.Accounts.AdminAuth

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    case AdminAuth.current_email(conn) do
      nil ->
        refuse(conn)

      email ->
        assign(conn, :admin_email, email)
    end
  end

  defp refuse(conn) do
    conn
    |> remember_path()
    |> redirect(to: login_path(conn))
    |> halt()
  end

  defp remember_path(%Plug.Conn{method: "GET"} = conn),
    do: put_session(conn, "admin_return_to", current_path(conn))

  defp remember_path(conn), do: conn

  @doc """
  The sign-in URL that returns to the requested page (path and query) after
  sign-in, for a GET; the plain sign-in page otherwise. The admin pages use
  `/admin/login`, every other page `/sign-in` (the same card).
  """
  @spec login_path(Plug.Conn.t()) :: String.t()
  def login_path(conn) do
    return_to = conn.method == "GET" && AdminAuth.safe_return_to(current_path(conn))
    query = if return_to, do: URI.encode_query(%{"return_to" => return_to})
    URI.to_string(%URI{path: sign_in_page(conn.path_info), query: query})
  end

  defp sign_in_page(["admin" | _]), do: "/admin/login"
  defp sign_in_page(_path_info), do: "/sign-in"
end
