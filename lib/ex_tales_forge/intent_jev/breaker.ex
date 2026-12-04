defmodule TalesForge.IntentJev.Breaker do
  @moduledoc """
  The circuit breaker for a failing Jev setup. A 401 or 403 from TypeSafe (a
  rejected key) or a missing key is a setup fault, not a bad moment: calling
  again only repeats it. Tripping the breaker opens the circuit; until the
  cooldown (15 minutes) passes or the app restarts, it stays open and no Jev
  call is made. The player still gets the Elixir fallback (`TalesForge.IntentJev`).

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
