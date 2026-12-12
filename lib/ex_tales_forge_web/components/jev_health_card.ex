defmodule TalesForgeWeb.JevHealthCard do
  @moduledoc """
  The Jev health block of the admin costs page: how the play turns of the last
  24 hours were read (`TalesForge.AI.Calls.JevHealth`), with a red banner on an
  unrecognised `INTENT_JEV` value, any auth error, or a fallback rate over the
  limit.
  """

  use Phoenix.Component

  attr :health, :map, required: true

  def card(assigns) do
    ~H"""
    <section id="costs-jev" class="space-y-2">
      <p
        :if={@health.alert?}
        id="costs-jev-alert"
        role="alert"
        class="rounded border-2 border-[var(--paper-danger-ink)] bg-[var(--paper-panel)] px-3 py-2 text-sm font-semibold text-[var(--paper-danger-ink)]"
      >
        {alert(@health)}
      </p>
      <p id="costs-jev-health" class="text-sm text-[var(--paper-muted)]">
        Play turns, last {@health.window_hours} h: read by Jev {@health.jev}, by the Elixir reader {@health.alias}, fell back from Jev {@health.fallback} ({rate(
          @health
        )}).
      </p>
    </section>
    """
  end

  defp alert(%{invalid_intent_jev: raw}) when is_binary(raw) and raw != "" do
    "INTENT_JEV is not a recognised value (got #{inspect(raw)}); it is treated as off, " <>
      "so every game uses the Elixir reader. Set INTENT_JEV to on or off."
  end

  defp alert(%{auth_errors: n} = health) when n > 0 do
    "Jev setup fault: #{n} call(s) in the last #{health.window_hours} h were rejected or had no key " <>
      "(401/403, missing key, or the breaker is open). Players get the Elixir fallback. " <>
      "Check TYPESAFE_INTENT_API_KEY."
  end

  defp alert(health) do
    "Jev fallback rate is #{round(health.fallback_rate * 100)}% over the last #{health.window_hours} h " <>
      "(limit #{round(health.max_fallback_rate * 100)}%). Players get the Elixir fallback."
  end

  defp rate(%{fallback_rate: nil, min_turns: min}),
    do: "fallback rate not measured under #{min} turns"

  defp rate(%{fallback_rate: rate}), do: "#{round(rate * 100)}% fallback"
end
