defmodule TalesForge.Accounts.PlayerAuth.X do
  @moduledoc """
  When you sign in with X, this module reads your X account id and your
  handle. It uses them only to sign you in. Right after that,
  `TalesForge.Accounts.PlayerAuth.X.Revoke` (below, in this file) hands the access token
  back to X. The token is never stored.
  """

  alias Assent.Strategy.OAuth2
  alias TalesForge.Accounts.PlayerAuth.X.Revoke
  alias TalesForge.Accounts.Players.Profile

  @callback_path "/auth/x/callback"
  @scope "tweet.read users.read"
  @user_params %{"user.fields" => "username"}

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
    with {:ok, user} <- OAuth2.fetch_user(config, token, @user_params) do
      Revoke.after_profile(config, token)
      {:ok, user}
    end
  end

  defp profile(%{"data" => %{"id" => id, "username" => username}})
       when is_binary(id) and is_binary(username) do
    {:ok, %Profile{x_user_id: id, x_username: username}}
  end

  defp profile(_user), do: {:error, :no_profile}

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

defmodule TalesForge.Accounts.PlayerAuth.X.Revoke do
  @moduledoc """
  This module hands the X access token back right after sign-in. The app
  never stores the token. If the hand-back fails, sign-in still completes,
  and a warning is logged with no token in it. The sign-in flow is in
  `TalesForge.Accounts.PlayerAuth.X` (above, in this file).
  """

  require Logger

  alias Assent.Strategy

  @revoke_url "https://api.x.com/2/oauth2/revoke"

  @doc """
  Posts `token` and `token_type_hint=access_token` to X, with Basic client
  auth. Always returns `:ok`.
  """
  @spec after_profile(Keyword.t(), map()) :: :ok
  def after_profile(config, %{"access_token" => access})
      when is_binary(access) and access != "" do
    auth = Base.encode64("#{config[:client_id]}:#{config[:client_secret]}")

    :post
    |> Strategy.http_request(
      @revoke_url,
      URI.encode_query(%{"token" => access, "token_type_hint" => "access_token"}),
      [
        {"content-type", "application/x-www-form-urlencoded"},
        {"authorization", "Basic #{auth}"}
      ],
      config
    )
    |> result()
  end

  def after_profile(_config, _token), do: warn("missing token")

  defp result({:ok, %{status: status}}) when status in 200..299, do: :ok
  defp result({_, %{status: status}}) when is_integer(status), do: warn("HTTP #{status}")

  defp result({:error, %{response: %{status: status}}}) when is_integer(status),
    do: warn("HTTP #{status}")

  defp result(_other), do: warn("request failed")

  defp warn(reason) do
    Logger.warning("X sign-in could not revoke the access token (#{reason})")
    :ok
  end
end
