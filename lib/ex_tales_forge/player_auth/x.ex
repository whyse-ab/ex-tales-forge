defmodule TalesForge.PlayerAuth.X do
  @moduledoc """
  "Sign in with X": OAuth 2.0 authorization code with PKCE (S256) through
  `Assent.Strategy.OAuth2`. The app is a confidential client
  (X_OAUTH_CLIENT_ID, X_OAUTH_CLIENT_SECRET; client secret basic auth).

  The scopes are `tweet.read users.read users.email`; X needs `tweet.read` for
  `GET /2/users/me`. The access token is used in the callback only and is
  never stored. The callback gives a `TalesForge.Players.Profile`: the X id,
  the handle, the domain of the confirmed email and the ids of the
  affiliated accounts.
  """

  alias Assent.Strategy.OAuth2
  alias TalesForge.Players.Profile

  @callback_path "/auth/x/callback"
  @scope "tweet.read users.read users.email"
  # Official GET /2/users/me expansions (X API v2 OpenAPI 2.175):
  # affiliation, most_recent_post_id, pinned_post_id.
  # https://docs.x.com/x-api/users/get-my-user
  # https://docs.x.com/openapi.json
  @user_params %{"user.fields" => "confirmed_email,username", "expansions" => "affiliation"}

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
  code, and reads the profile. `{:error, reason}` for a missing or wrong
  state, an error from X, or a profile without an id.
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
  # The `Assent` strategy callback: `GET /2/users/me` with the fields we need.
  @spec fetch_user(Keyword.t(), map()) :: {:ok, map()} | {:error, term()}
  def fetch_user(config, token), do: OAuth2.fetch_user(config, token, @user_params)

  defp profile(%{"data" => %{"id" => id, "username" => username} = data})
       when is_binary(id) and is_binary(username) do
    {:ok,
     %Profile{
       x_user_id: id,
       x_username: username,
       email_domain: email_domain(data["confirmed_email"]),
       affiliation_ids: affiliation_ids(data["affiliation"])
     }}
  end

  defp profile(_user), do: {:error, :no_profile}

  defp email_domain(email) when is_binary(email) do
    case String.split(email, "@") do
      [_name, domain] when domain != "" -> domain |> String.trim() |> String.downcase()
      _ -> nil
    end
  end

  defp email_domain(_email), do: nil

  defp affiliation_ids(%{"user_id" => ids}) when is_list(ids), do: Enum.map(ids, &to_string/1)
  defp affiliation_ids(_affiliation), do: []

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
