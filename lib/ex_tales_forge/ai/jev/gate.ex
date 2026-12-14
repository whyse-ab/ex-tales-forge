defmodule TalesForge.AI.Jev.Gate do
  @moduledoc """
  Whether a Jev call can be made right now, for both Jev callers
  (`TalesForge.AI.Jev.Intent`, `TalesForge.Characters.Creation.Read.Jev`).

  `check/1` is `:ok`, or `{:error, :no_key}` (no `TYPESAFE_INTENT_API_KEY`) or
  `{:error, :circuit_open}` (`TalesForge.AI.Jev.Breaker` is open after a
  rejected key). In both cases nothing is called and the fault is reported
  (`TalesForge.AI.Jev.Failure.report/2`); the caller falls back.
  `log_setup/0` is the one boot log line.
  """

  require Logger

  alias TalesForge.AI.Jev.{Breaker, Failure}
  alias TalesForge.Ops.Config

  @doc "True when the `:intent` Jev endpoint has a key (`TYPESAFE_INTENT_API_KEY`)."
  @spec configured?() :: boolean()
  def configured? do
    case Application.get_env(:jev, :endpoints, [])[:intent][:api_key] do
      key when is_binary(key) -> String.trim(key) != ""
      _ -> false
    end
  end

  @doc "`:ok` when a call may be made; else the reported reason it may not. `where` names the call (ids only)."
  @spec check(String.t()) :: :ok | {:error, :no_key | :circuit_open}
  def check(where) do
    cond do
      not configured?() -> skip(:no_key, where)
      Breaker.open?() -> skip(:circuit_open, where)
      true -> :ok
    end
  end

  defp skip(type, where) do
    Failure.report(type, where)
    {:error, type}
  end

  @doc """
  The boot log line: whether this VM has a Jev key and the state of the global
  `INTENT_JEV` switch. No call, no cost, never the key. A missing key with a
  mode that reads turns, or an unrecognised `INTENT_JEV` value, is an error.
  The raw invalid value is logged (at most 40 characters), never from
  `config/runtime.exs`.
  """
  @spec log_setup() :: :ok
  def log_setup do
    configured = configured?()
    mode = Config.intent_jev_mode()
    invalid = Config.intent_jev_invalid()
    Logger.log(setup_level(configured, mode, invalid), setup_line(configured, mode, invalid))
  end

  defp setup_level(_configured, _mode, invalid) when is_binary(invalid), do: :error
  defp setup_level(false, mode, _invalid) when mode != :off, do: :error
  defp setup_level(_configured, _mode, _invalid), do: :info

  defp setup_line(configured, mode, invalid) when is_binary(invalid),
    do: "jev intent setup configured=#{configured} mode=#{mode} invalid_intent_jev=#{invalid}"

  defp setup_line(configured, mode, _invalid),
    do: "jev intent setup configured=#{configured} mode=#{mode}"
end

defmodule TalesForge.AI.Jev.Breaker do
  @moduledoc """
  The circuit breaker for a failing Jev setup. A 401 or 403 from TypeSafe (a
  rejected key) or a missing key is a setup fault, not a bad moment: calling
  again only repeats it. Tripping the breaker opens the circuit; until the
  cooldown (15 minutes) passes or the app restarts, it stays open and no Jev
  call is made. The player still gets the Elixir fallback (`TalesForge.AI.Jev.Intent`).

  The state is one `:persistent_term` holding the time the circuit opened
  (monotonic, so it dies with the VM). Each Fly app runs one machine, so one
  breaker per VM is the whole state. After the cooldown the next call goes
  through; a new auth fault opens the circuit again.

  Off in the test environment (`config :ex_tales_forge, :jev_breaker, false`),
  so a stubbed 401 in one test cannot close Jev for another.
  """

  @key {__MODULE__, :opened_at}
  @default_cooldown_ms :timer.minutes(15)

  @doc "True while the circuit is open: no Jev call is made."
  @spec open?() :: boolean()
  def open? do
    with true <- enabled?(),
         at when is_integer(at) <- :persistent_term.get(@key, nil) do
      now() - at < cooldown_ms()
    else
      _ -> false
    end
  end

  @doc """
  Opens the circuit. `:opened` when it was closed (the caller logs the fault at
  error level), `:already_open` when it was open, `:disabled` when the breaker
  is off.
  """
  @spec trip() :: :opened | :already_open | :disabled
  def trip do
    cond do
      not enabled?() ->
        :disabled

      open?() ->
        :already_open

      true ->
        :persistent_term.put(@key, now())
        :opened
    end
  end

  @doc "Closes the circuit."
  @spec reset() :: :ok
  def reset do
    :persistent_term.erase(@key)
    :ok
  end

  @spec cooldown_ms() :: non_neg_integer()
  def cooldown_ms,
    do: Application.get_env(:ex_tales_forge, :jev_breaker_cooldown_ms, @default_cooldown_ms)

  defp enabled?, do: Application.get_env(:ex_tales_forge, :jev_breaker, true)
  defp now, do: System.monotonic_time(:millisecond)
end

defmodule TalesForge.AI.Jev.Failure do
  @moduledoc """
  What a failed Jev call is and how loudly it is reported. The one place both
  Jev callers (`TalesForge.AI.Jev.Intent`, `TalesForge.Characters.Creation.Read.Jev`)
  turn an error into a type, an `ai_calls.meta`, a log line and the breaker.
  (It replaces `TalesForge.AI.Calls.JevError`, which only built the meta, and
  the two separate error handlers of the callers.)

  `classify/1` gives the type:

    * `:auth` — 401 or 403: TypeSafe rejected the key. A setup fault.
    * `:no_key` — no `TYPESAFE_INTENT_API_KEY`. A setup fault.
    * `:circuit_open` — the breaker (`TalesForge.AI.Jev.Breaker`) is open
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

  alias TalesForge.AI.Jev.Breaker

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

      iex> TalesForge.AI.Jev.Failure.classify(%Jev.Error{status: 401})
      :auth
      iex> TalesForge.AI.Jev.Failure.classify(%Jev.Error{status: 529})
      :server_error
      iex> TalesForge.AI.Jev.Failure.classify(%Jev.Error{status: 422})
      :http_error
      iex> TalesForge.AI.Jev.Failure.classify(%{reason: :timeout})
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

      iex> TalesForge.AI.Jev.Failure.meta(%Jev.Error{status: 422, body: %{"detail" => "I slip the innkeeper a note"}})
      %{"error_type" => "http_error", "error" => "status 422"}
      iex> TalesForge.AI.Jev.Failure.meta(%Jev.Error{status: 401, body: %{"detail" => "bad key"}})
      %{"error_type" => "auth", "error" => "status 401"}
      iex> TalesForge.AI.Jev.Failure.meta(%{reason: :timeout})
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

defmodule TalesForge.AI.Jev.Switch do
  @moduledoc """
  Parses the global `INTENT_JEV` switch. `config/runtime.exs` uses this so a
  typo cannot raise and crash-loop the machine. An unknown value, including
  the old `shadow`, is `:off`; the raw value (trimmed, at most 40 characters)
  is kept for the boot log (`TalesForge.AI.Jev.Gate.log_setup/0`) and the
  costs banner.
  """

  @doc ~S"""
  Parses `INTENT_JEV`. Never raises. Unset or blank is `:on` (the release
  default). An unknown value, including `shadow`, is `:off` and the raw
  (trimmed, at most 40 characters) is returned so it can be logged and shown.

      iex> TalesForge.AI.Jev.Switch.parse(nil)
      {:ok, :on}
      iex> TalesForge.AI.Jev.Switch.parse("off")
      {:ok, :off}
      iex> TalesForge.AI.Jev.Switch.parse("shadow")
      {:invalid, :off, "shadow"}
      iex> TalesForge.AI.Jev.Switch.parse(String.duplicate("x", 41))
      {:invalid, :off, String.duplicate("x", 40)}
  """
  @spec parse(String.t() | nil) :: {:ok, :on | :off} | {:invalid, :off, String.t()}
  def parse(value) when value in [nil, ""], do: {:ok, :on}

  def parse(value) when is_binary(value) do
    raw = String.trim(value)

    case String.downcase(raw) do
      "off" -> {:ok, :off}
      v when v in ["", "on"] -> {:ok, :on}
      _ -> {:invalid, :off, String.slice(raw, 0, 40)}
    end
  end
end
