defmodule TalesForge.PlayerAuth.X.Revoke do
  @moduledoc """
  Revokes the X access token after `GET /2/users/me` succeeds. A failed
  revoke is logged with no token in the log, and sign-in still completes.
  """

  require Logger

  alias Assent.Strategy

  @revoke_url "https://api.x.com/2/oauth2/revoke"

  @doc """
  Posts `token` and `token_type_hint=access_token` to X, with Basic client
  auth. Always returns `:ok`.
  """
  @spec after_profile(Keyword.t(), map()) :: :ok
  def after_profile(config, token) do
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
        |> result()

      _ ->
        warn("missing token")
    end
  end

  defp result(response) do
    case status(response) do
      status when is_integer(status) and status in 200..299 -> :ok
      status when is_integer(status) -> warn("HTTP #{status}")
      :unknown -> warn("request failed")
    end
  end

  defp status({:ok, %{status: status}}), do: status
  defp status({:error, %{status: status}}), do: status
  defp status({:error, %{response: %{status: status}}}), do: status
  defp status(_other), do: :unknown

  defp warn(reason) do
    Logger.warning("X sign-in could not revoke the access token (#{reason})")
    :ok
  end
end
