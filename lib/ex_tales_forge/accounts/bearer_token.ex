defmodule TalesForge.Accounts.BearerToken do
  @moduledoc """
  The bearer token of a machine-to-machine `/internal/*` endpoint, read from
  the app config `key` (`config :ex_tales_forge, key, token: ...`, set from a
  Fly secret in `config/runtime.exs`). Checked with `TalesForgeWeb.PeerToken`.
  """

  @doc """
  The trimmed `:token` under config `key`, or nil when unset or blank (then
  the endpoint is off).
  """
  @spec configured(atom()) :: String.t() | nil
  def configured(key) do
    with token when is_binary(token) <- Application.get_env(:ex_tales_forge, key, [])[:token],
         trimmed when trimmed != "" <- String.trim(token) do
      trimmed
    else
      _ -> nil
    end
  end
end
