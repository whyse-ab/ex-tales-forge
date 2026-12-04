defmodule TalesForge.IntentJev.Failure do
  @moduledoc """
  What a failed Jev call is and how loudly it is reported. The one place both
  Jev callers (`TalesForge.IntentJev`, `TalesForge.CharacterCreation.Read.Jev`)
  turn an error into a type, an `ai_calls.meta`, a log line and the breaker.
  (It replaces `TalesForge.AICalls.JevError`, which only built the meta, and
  the two separate error handlers of the callers.)

  `classify/1` gives the type:

    * `:auth` — 401 or 403: TypeSafe rejected the key. A setup fault.
    * `:no_key` — no `TYPESAFE_INTENT_API_KEY`. A setup fault.
    * `:circuit_open` — the breaker (`TalesForge.IntentJev.Breaker`) is open
      after one of those: no call was made.
    * `:timeout`, `:server_error` (5xx), `:http_error` (other statuses),
      `:crashed`, `:error` — normal fallbacks.

  `report/2` logs it (a setup fault at error level, the rest at warning, an
  open circuit at info) with the type and the status only, never the body,
  the headers or the key, opens the breaker on `:auth`, and returns the type
  with the `ai_calls.meta` of the row.

  The meta is only `error_type` and, when the call had an HTTP status,
  `error` as `"status 422"`. A 422 can echo the player's line, so the body,
  the headers, the exception message and the key are never stored or logged.
  """

  require Logger

  alias TalesForge.IntentJev.Breaker

  @setup_faults [:auth, :no_key]

  @type type ::
          :auth
          | :no_key
          | :circuit_open
          | :timeout
          | :server_error
          | :http_error
          | :crashed
          | :error

  @doc ~S"""
  The type of a Jev error.

      iex> TalesForge.IntentJev.Failure.classify(%Jev.Error{status: 401})
      :auth
      iex> TalesForge.IntentJev.Failure.classify(%Jev.Error{status: 529})
      :server_error
      iex> TalesForge.IntentJev.Failure.classify(%Jev.Error{status: 422})
      :http_error
      iex> TalesForge.IntentJev.Failure.classify(%{reason: :timeout})
      :timeout
  """
  @spec classify(term()) :: type()
  def classify(type) when type in [:no_key, :circuit_open, :crashed], do: type
  def classify(%{reason: :timeout}), do: :timeout
  def classify(%{status: status}) when status in [401, 403], do: :auth
  def classify(%{status: status}) when is_integer(status) and status >= 500, do: :server_error
  def classify(%{status: status}) when is_integer(status), do: :http_error
  def classify(_error), do: :error

  @doc """
  Reports a failed Jev call: logs it, trips the breaker on `:auth`, returns
  `{type, meta}`. `where` says which call it was (ids only, no player text).
  """
  @spec report(term(), String.t()) :: {type(), %{String.t() => String.t()}}
  def report(error, where) do
    type = classify(error)
    log(type, status(error), where)
    if type == :auth, do: Breaker.trip()
    {type, meta(error, type)}
  end

  @doc ~S"""
  The `ai_calls.meta` of a failed Jev call: the type, and the status when there
  is one. Never the body.

      iex> TalesForge.IntentJev.Failure.meta(%Jev.Error{status: 422, body: %{"detail" => "I slip the innkeeper a note"}})
      %{"error_type" => "http_error", "error" => "status 422"}
      iex> TalesForge.IntentJev.Failure.meta(%Jev.Error{status: 401, body: %{"detail" => "bad key"}})
      %{"error_type" => "auth", "error" => "status 401"}
      iex> TalesForge.IntentJev.Failure.meta(%{reason: :timeout})
      %{"error_type" => "timeout"}
  """
  @spec meta(term()) :: %{String.t() => String.t()}
  def meta(error), do: meta(error, classify(error))

  defp meta(error, type) do
    base = %{"error_type" => Atom.to_string(type)}

    case status(error) do
      nil -> base
      status -> Map.put(base, "error", "status #{status}")
    end
  end

  # A setup fault is an error, once per cooldown: the breaker opens on it, and
  # while it is open the same fault is only info. A missing key trips the
  # breaker for the same reason, not to stop calls (there are none).
  defp log(type, status, where) when type in @setup_faults do
    level = if type == :no_key, do: no_key_level(), else: :error

    Logger.log(
      level,
      "jev setup fault where=#{where} error_type=#{type} status=#{status || "none"}"
    )
  end

  defp log(:circuit_open, _status, where),
    do: Logger.info("jev skipped where=#{where} error_type=circuit_open")

  defp log(type, status, where),
    do: Logger.warning("jev failed where=#{where} error_type=#{type} status=#{status || "none"}")

  defp no_key_level, do: if(Breaker.trip() == :opened, do: :error, else: :info)

  defp status(%{status: status}) when is_integer(status), do: status
  defp status(_error), do: nil
end
