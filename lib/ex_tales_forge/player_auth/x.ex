defmodule TalesForge.PlayerAuth.X do
  @moduledoc """
  "Sign in with X": OAuth 2.0 authorization code with PKCE (S256) through
  `Assent.Strategy.OAuth2`. The app is a confidential client
  (X_OAUTH_CLIENT_ID, X_OAUTH_CLIENT_SECRET; client secret basic auth).

  The scopes are `tweet.read users.read`; X needs `tweet.read` for
  `GET /2/users/me`. After that call succeeds, the access token is revoked
  (`POST /2/oauth2/revoke`). The token is used in the callback only and is
  never stored. A failed revoke is logged with no token in the log, and
  sign-in still completes. The callback gives a `TalesForge.Players.Profile`:
  the X id and the handle. No email is requested or stored.
  """

  require Logger

  alias Assent.Strategy
  alias Assent.Strategy.OAuth2
  alias TalesForge.Players.Profile

  @callback_path "/auth/x/callback"
  @scope "tweet.read users.read"
  @user_params %{"user.fields" => "username"}
  @revoke_url "https://api.x.com/2/oauth2/revoke"

  @doc "The path of the OAuth callback on this app."
  @spec callback_path() :: String.t()
  def callback_path, do: @callback_path

  @doc "True when both X_OAUTH_CLIENT_ID and X_OAUTH_CLIENT_SECRET are set."
  @spec enabled?() :: boolean()
  def enabled? do
    oauth = Application.get_env(:ex_tales_forge, :x_oauth, [])
    present?(oauth[:client_id]) and present?(oauth[:client_secret])
  end

  @doc """
  Starts the flow: `{:ok, %{url: url, session_params: params}}`. Keep
  `params` (the state and the PKCE verifier) in the session for `callback/3`.
  """
  @spec authorize_url(String.t()) ::
          {:ok, %{url: String.t(), session_params: map()}} | {:error, term()}
  def authorize_url(redirect_uri), do: OAuth2.authorize_url(config(redirect_uri))

  @doc """
  Handles the callback: checks the state, sends the PKCE verifier with the
  code, reads the profile, and revokes the access token. `{:error, reason}`
  for a missing or wrong state, an error from X, or a profile without an id.
  """
  @spec callback(map(), map() | nil, String.t()) :: {:ok, Profile.t()} | {:error, term()}
  def callback(params, %{state: state} = session_params, redirect_uri)
      when is_binary(state) and state != "" do
    config = Keyword.put(config(redirect_uri), :session_params, session_params)

    with {:ok, %{user: user}} <- OAuth2.callback(config, params, __MODULE__) do
      profile(user)
    end
  end

  def callback(_params, _session_params, _redirect_uri), do: {:error, :missing_state}

  @doc false
  # The `Assent` strategy callback: `GET /2/users/me`, then revoke the token.
  @spec fetch_user(Keyword.t(), map()) :: {:ok, map()} | {:error, term()}
  def fetch_user(config, token) do
    case OAuth2.fetch_user(config, token, @user_params) do
      {:ok, user} ->
        revoke_access_token(config, token)
        {:ok, user}

      error ->
        error
    end
  end

  defp profile(%{"data" => %{"id" => id, "username" => username}})
       when is_binary(id) and is_binary(username) do
    {:ok, %Profile{x_user_id: id, x_username: username}}
  end

  defp profile(_user), do: {:error, :no_profile}

  # After /2/users/me succeeds: hand the access back. A failed revoke must
  # not block sign-in, and the log must not contain the token.
  defp revoke_access_token(config, token) do
    case token["access_token"] do
      access when is_binary(access) and access != "" ->
        auth = Base.encode64("#{config[:client_id]}:#{config[:client_secret]}")

        headers = [
          {"content-type", "application/x-www-form-urlencoded"},
          {"authorization", "Basic #{auth}"}
        ]

        body = URI.encode_query(%{"token" => access, "token_type_hint" => "access_token"})

        :post
        |> Strategy.http_request(@revoke_url, body, headers, config)
        |> revoke_result()

      _ ->
        Logger.warning("X sign-in could not revoke the access token (missing token)")
        :ok
    end
  end

  defp revoke_result(result) do
    case http_status(result) do
      status when is_integer(status) and status in 200..299 ->
        :ok

      status when is_integer(status) ->
        Logger.warning("X sign-in could not revoke the access token (HTTP #{status})")
        :ok

      :unknown ->
        Logger.warning("X sign-in could not revoke the access token (request failed)")
        :ok
    end
  end

  defp http_status({:ok, %{status: status}}), do: status
  defp http_status({:error, %{status: status}}), do: status
  defp http_status({:error, %{response: %{status: status}}}), do: status
  defp http_status(_other), do: :unknown

  defp config(redirect_uri) do
    oauth = Application.get_env(:ex_tales_forge, :x_oauth, [])

    [
      client_id: oauth[:client_id],
      client_secret: oauth[:client_secret],
      redirect_uri: redirect_uri,
      base_url: "https://api.x.com",
      authorize_url: "https://x.com/i/oauth2/authorize",
      token_url: "/2/oauth2/token",
      user_url: "/2/users/me",
      auth_method: :client_secret_basic,
      code_verifier: true,
      authorization_params: [scope: @scope],
      http_adapter:
        {Assent.HTTPAdapter.Req, [retry: false, receive_timeout: 10_000] ++ req_options()}
    ]
  end

  # Test hook: config :ex_tales_forge, :x_req_options, plug: {Req.Test, ...}
  defp req_options, do: Application.get_env(:ex_tales_forge, :x_req_options, [])

  defp present?(value), do: is_binary(value) and String.trim(value) != ""
end
