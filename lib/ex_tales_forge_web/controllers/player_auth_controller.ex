defmodule TalesForgeWeb.PlayerAuthController do
  @moduledoc """
  Player sign-in: "Sign in with X" (`TalesForge.Accounts.PlayerAuth.X`) and the
  reviewer access code (`TalesForge.Accounts.ReviewerAuth`). An admitted X player goes
  to the page they asked for, or home; a waitlisted player goes to
  `/waitlist`. A failed sign-in goes back to `/sign-in` with a short message.
  """
  use TalesForgeWeb, :controller

  require Logger

  alias TalesForge.Accounts.AdminAuth
  alias TalesForge.Accounts.PlayerAuth
  alias TalesForge.Accounts.PlayerAuth.X
  alias TalesForge.Accounts.Players
  alias TalesForge.Accounts.Players.Player
  alias TalesForge.Accounts.ReviewerAuth

  # The OAuth state and the PKCE verifier for the round trip; single use.
  @state_key "x_oauth"
  @return_key "admin_return_to"

  plug :require_x when action in [:x_request, :x_callback]

  @doc "Starts the X OAuth flow: redirects to X."
  @spec x_request(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def x_request(conn, params) do
    conn =
      case AdminAuth.safe_return_to(params["return_to"]) do
        nil -> conn
        path -> put_session(conn, @return_key, path)
      end

    case X.authorize_url(redirect_uri()) do
      {:ok, %{url: url, session_params: session_params}} ->
        conn
        |> put_session(@state_key, session_params)
        |> redirect(external: url)

      {:error, error} ->
        Logger.warning("X sign-in could not start: #{inspect(error)}")
        fail(conn, "X sign-in is resting for a moment. Please try again soon.")
    end
  end

  @doc "X OAuth callback: signs in an admitted player, sends a waitlisted one to the waitlist."
  @spec x_callback(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def x_callback(conn, params) do
    session_params = get_session(conn, @state_key)
    conn = delete_session(conn, @state_key)

    with {:ok, profile} <- X.callback(params, session_params, redirect_uri()),
         {:ok, player} <- Players.sign_in(profile) do
      signed_in(conn, player)
    else
      {:error, :revoked} ->
        fail(conn, "Access for this X account is closed. Ask the team to open it again.")

      {:error, error} ->
        Logger.info("X sign-in failed: #{inspect(error)}")
        fail(conn, "X sign-in didn't complete. Please try again.")
    end
  end

  @doc "The reviewer access code form on `/sign-in`."
  @spec reviewer(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def reviewer(conn, params) do
    case ReviewerAuth.check_code(params["code"]) do
      {:ok, owner} ->
        conn
        |> PlayerAuth.put_reviewer(owner)
        |> put_flash(:info, "Signed in as a reviewer.")
        |> redirect(to: ~p"/")

      :error ->
        fail(conn, "That code didn't open the door. Check it and try again.")
    end
  end

  defp signed_in(conn, %Player{status: "admitted", x_username: username} = player) do
    return_to = AdminAuth.safe_return_to(get_session(conn, @return_key)) || ~p"/"

    conn
    |> PlayerAuth.put_player(player)
    |> put_flash(:info, "Signed in with X as @#{username}")
    |> redirect(to: return_to)
  end

  defp signed_in(conn, %Player{} = player) do
    conn
    |> PlayerAuth.put_player(player)
    |> redirect(to: ~p"/waitlist")
  end

  defp fail(conn, message) do
    conn
    |> put_flash(:error, message)
    |> redirect(to: ~p"/sign-in")
  end

  defp require_x(conn, _opts) do
    if X.enabled?() do
      conn
    else
      conn
      |> fail("Sign in with X opens soon. The team signs in with GitHub.")
      |> halt()
    end
  end

  # The absolute callback URL follows this endpoint (PHX_HOST), so the X app
  # must list https://<PHX_HOST>/auth/x/callback.
  defp redirect_uri, do: TalesForgeWeb.Endpoint.url() <> X.callback_path()
end
