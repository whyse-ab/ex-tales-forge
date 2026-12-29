defmodule TalesForgeWeb.Inn3DController do
  @moduledoc """
  Serves the 3D Valley Inn client and gives signed-in viewers a socket token.
  """
  use TalesForgeWeb, :controller

  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, _params) do
    if String.ends_with?(conn.request_path, "/") do
      serve(
        conn,
        File.read(Application.app_dir(:ex_tales_forge, "priv/static/3d/inn/index.html"))
      )
    else
      redirect(conn, to: "/3d/inn/")
    end
  end

  defp serve(conn, {:ok, body}), do: html(conn, body)

  defp serve(conn, {:error, :enoent}),
    do:
      conn
      |> put_status(503)
      |> text("Build the site with the 3D bundle to open the 3D Valley Inn.")

  @spec token(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def token(conn, _params) do
    body =
      case TalesForge.Accounts.viewer(conn) do
        nil ->
          %{token: nil, sign_in_url: "/sign-in"}

        viewer ->
          token =
            Phoenix.Token.sign(TalesForgeWeb.Endpoint, "inn_socket", %{
              owner: viewer.owner,
              team?: viewer.team?
            })

          %{token: token, label: viewer.label}
      end

    conn |> put_resp_header("cache-control", "no-store") |> json(body)
  end
end
