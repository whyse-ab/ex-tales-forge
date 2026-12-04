defmodule TalesForge.AICalls.JevHealth do
  @moduledoc """
  How the play turns of the last 24 hours were read, for the admin costs page,
  from the `path` and `reason` of their `turn.intent` rows
  (`TalesForge.IntentJev.Path`): `:jev` (Jev answered), `:alias` (the
  Elixir reader, no Jev call by design) and `:fallback` (Jev was meant to read
  and failed).

  `:fallback_rate` is fallbacks over `:jev` plus `:fallback`, and nil under
  #{5} such turns. `:auth_errors` counts the setup faults (a rejected or
  missing key, an open circuit) in `ai_calls` over the same window.

  `:alert?` is true on an unrecognised `INTENT_JEV` value (a typo is treated
  as off, and must not be silent), on any auth error, or on a fallback rate
  over #{20}% with at least #{5} `:jev` plus `:fallback` turns: the red banner.
  """

  import Ecto.Query

  alias TalesForge.Config
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @window_hours 24
  @max_rate 0.20
  @min_turns 5

  @doc "The summary for the window ending at `now`."
  @spec summary(DateTime.t()) :: map()
  def summary(%DateTime{} = now) do
    since = DateTime.add(now, -@window_hours * 3600, :second)
    paths = path_counts(since)
    auth_errors = auth_errors(since)
    jev = Map.get(paths, "jev", 0)
    fallback = Map.get(paths, "fallback", 0)
    rate = if jev + fallback >= @min_turns, do: fallback / (jev + fallback)
    invalid = Config.intent_jev_invalid()

    %{
      window_hours: @window_hours,
      jev: jev,
      alias: Map.get(paths, "alias", 0),
      fallback: fallback,
      auth_errors: auth_errors,
      fallback_rate: rate,
      max_fallback_rate: @max_rate,
      min_turns: @min_turns,
      invalid_intent_jev: invalid,
      alert?: is_binary(invalid) or auth_errors > 0 or (rate != nil and rate > @max_rate)
    }
  end

  defp path_counts(since) do
    AICall
    |> where([c], c.purpose == "turn.intent" and c.inserted_at >= ^since)
    |> group_by([c], fragment("?->>'path'", c.meta))
    |> select([c], {fragment("?->>'path'", c.meta), count(c.id)})
    |> Repo.all()
    |> Map.new()
  end

  defp auth_errors(since) do
    AICall
    |> where([c], c.inserted_at >= ^since)
    |> where(
      [c],
      (c.call_type == "jev" and fragment("?->>'error_type'", c.meta) == "auth") or
        (c.purpose == "turn.intent" and
           fragment("?->>'reason'", c.meta) in ["auth", "no_key", "circuit_open"])
    )
    |> select([c], count(c.id))
    |> Repo.one()
  end
end
