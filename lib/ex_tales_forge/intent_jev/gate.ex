defmodule TalesForge.IntentJev.Gate do
  @moduledoc """
  Whether a Jev call can be made right now, for both Jev callers
  (`TalesForge.IntentJev`, `TalesForge.CharacterCreation.Read.Jev`).

  `check/1` is `:ok`, or `{:error, :no_key}` (no `TYPESAFE_INTENT_API_KEY`) or
  `{:error, :circuit_open}` (`TalesForge.IntentJev.Breaker` is open after a
  rejected key). In both cases nothing is called and the fault is reported
  (`TalesForge.IntentJev.Failure.report/2`); the caller falls back.
  `log_setup/0` is the one boot log line.
  """

  require Logger

  alias TalesForge.Config
  alias TalesForge.IntentJev.{Breaker, Failure}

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
  `INTENT_JEV` switch. No call, no cost, never the key. A missing key with a mode that reads
  turns is an error.
  """
  @spec log_setup() :: :ok
  def log_setup do
    configured = configured?()
    mode = Config.intent_jev_mode()
    level = if mode != :off and not configured, do: :error, else: :info
    Logger.log(level, "jev intent setup configured=#{configured} mode=#{mode}")
  end
end
