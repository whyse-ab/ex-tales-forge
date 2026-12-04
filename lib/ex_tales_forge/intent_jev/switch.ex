defmodule TalesForge.IntentJev.Switch do
  @moduledoc """
  Parses the global `INTENT_JEV` switch. `config/runtime.exs` uses this so a
  typo cannot raise and crash-loop the machine. An unknown value, including
  the old `shadow`, is `:off`; the raw value (trimmed, at most 40 characters)
  is kept for the boot log (`TalesForge.IntentJev.Gate.log_setup/0`) and the
  costs banner.
  """

  @doc ~S"""
  Parses `INTENT_JEV`. Never raises. Unset or blank is `:on` (the release
  default). An unknown value, including `shadow`, is `:off` and the raw
  (trimmed, at most 40 characters) is returned so it can be logged and shown.

      iex> TalesForge.IntentJev.Switch.parse(nil)
      {:ok, :on}
      iex> TalesForge.IntentJev.Switch.parse("off")
      {:ok, :off}
      iex> TalesForge.IntentJev.Switch.parse("shadow")
      {:invalid, :off, "shadow"}
      iex> TalesForge.IntentJev.Switch.parse(String.duplicate("x", 41))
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
