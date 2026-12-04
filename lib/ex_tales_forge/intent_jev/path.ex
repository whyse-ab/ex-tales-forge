defmodule TalesForge.IntentJev.Path do
  @moduledoc """
  The `path` and `reason` every play turn's `turn.intent` row carries in its
  `meta`: `path` is how the turn was read, `reason` why. It does not depend on
  the session's Jev mode, so it stays the same if that mode is removed.

    * `jev` (`ok`): Jev answered.
    * `alias`: the Elixir reader, no Jev call, because of `reason`: `option`
      (the player clicked an option, no read needed) or the session's Jev mode
      (`mode_off`, `mode_shadow`).
    * `fallback`: Jev was meant to read the turn and the Elixir heuristic did,
      because of `reason`, a `TalesForge.IntentJev.Failure` type (`auth`,
      `no_key`, `circuit_open`, `timeout`, `server_error`, `http_error`,
      `crashed`, `error`).

  The costs page counts them (`TalesForge.AICalls.JevHealth`).
  """

  @doc ~S"""
  The meta for a `path` and `reason`.

      iex> TalesForge.IntentJev.Path.meta(:fallback, :timeout)
      %{"path" => "fallback", "reason" => "timeout"}
  """
  @spec meta(:jev | :alias | :fallback, atom() | String.t()) :: %{String.t() => String.t()}
  def meta(path, reason), do: %{"path" => to_string(path), "reason" => to_string(reason)}
end
