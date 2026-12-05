defmodule TalesForge.PlayerAuth.X.Revoke do
  @moduledoc """
  This module hands the X access token back right after sign-in. The app
  never stores the token. If the hand-back fails, sign-in still completes,
  and a warning is logged with no token in it. The sign-in flow is in
  `TalesForge.PlayerAuth.X` (in `x.ex`).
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
