defmodule TalesForgeWeb.AdminSessionController do
  @moduledoc """
  Logout for every identity: GitHub (`TalesForgeWeb.AdminGithubAuthController`),
  X and the reviewer code (`TalesForgeWeb.PlayerAuthController`).
  """

  use TalesForgeWeb, :controller

  alias TalesForge.Accounts.PlayerAuth

  @doc "Signs out (GitHub, X player or reviewer) and returns to the front door."
  @spec delete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete(conn, _params) do
    conn
    |> PlayerAuth.clear_session()
    |> put_flash(:info, "Signed out.")
    |> redirect(to: ~p"/")
  end
end
