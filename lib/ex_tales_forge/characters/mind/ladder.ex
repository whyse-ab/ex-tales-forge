defmodule TalesForge.Characters.Mind.Ladder do
  @moduledoc """
  The posture strategy ladders and escalation rules (#1235, #1244, decision 0116).

  One authoritative place for how a posture's starting strategy climbs under
  pressure or steps up on a social roll, including the `threaten_quietly` ->
  `leave` (`trust <= -0.6`) escalation.
  """

  alias TalesForge.Characters.Mind.Moves

  # The ladder of each starting strategy: rung 0 is the start.
  @ladders %{
    "deny" => ["deny", "obfuscate", "threaten_quietly"],
    "deflect" => ["deflect", "stall", "threaten_quietly"],
    "bargain" => ["bargain"]
  }

  @typedoc "The pressure count, the new trust and the move kind of this turn."
  @type turn :: {non_neg_integer(), float(), Moves.kind()}

  @doc """
  Steps up the ladder one rung at a time with the pressure count, and never
  steps back down while pressure continues.
  """
  @spec climb(String.t() | nil, String.t() | nil, turn()) :: String.t()
  def climb(start, previous, {pressure, trust, kind}) do
    ladder = ladder_for(start, trust, kind)
    top = length(ladder) - 1
    held = rung_of(ladder, previous)
    target = min(max(pressure - 1, 0), top)
    rung = (held + 1) |> min(target) |> max(held) |> max(0) |> min(top)
    at_rung(ladder, rung, trust)
  end

  @doc """
  Steps one rung up the posture's ladder from `current`. A `current` that is
  not on the ladder steps to the rung after the start. The top rung stays,
  escalating `threaten_quietly` to `leave` when `trust <= -0.6`.
  """
  @spec step_up(map(), String.t() | nil, float()) :: String.t()
  def step_up(%{strategy: "confess"}, _current, _trust), do: "confess"
  def step_up(_posture, "leave", _trust), do: "leave"
  def step_up(%{strategy: "bargain"}, _current, _trust), do: "bargain"

  def step_up(posture, current, trust) do
    ladder = ladder_for(posture.strategy, trust, :pressure)
    top = length(ladder) - 1
    held = rung_of(ladder, current)
    rung = if held < 0, do: min(1, top), else: min(held + 1, top)
    at_rung(ladder, rung, trust)
  end

  defp ladder_for(start, trust, kind),
    do: Map.get(@ladders, start) || fallback_ladder(trust, kind)

  defp at_rung(ladder, rung, trust) do
    case Enum.at(ladder, rung) do
      "threaten_quietly" when trust <= -0.6 -> "leave"
      strategy -> strategy
    end
  end

  defp fallback_ladder(trust, :pressure) when trust >= 0.3, do: ["bargain"]
  defp fallback_ladder(trust, _kind) when trust <= 0.0, do: @ladders["deny"]
  defp fallback_ladder(_trust, _kind), do: ["obfuscate", "stall", "threaten_quietly"]

  defp rung_of(ladder, previous) do
    top = length(ladder) - 1

    case Enum.find_index(ladder, &(&1 == previous)) do
      nil when previous in ["threaten_quietly", "leave"] -> top
      nil when previous in ["obfuscate", "stall"] -> min(1, top)
      nil -> -1
      index -> index
    end
  end
end
