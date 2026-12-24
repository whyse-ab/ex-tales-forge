defmodule TalesForge.Characters.Mind.Strategy do
  @moduledoc """
  The strategy of one mind step and the pressure count (#1235, decision 0116).

  The posture's `strategy` is the starting strategy of that posture. The
  pressure count (`runtime["mind_pressure"]`) rises by one on each new
  pressure, exposed or hostile turn and resets on a polite or helpful turn.
  With pressure, the strategy steps up the posture's ladder one rung at a
  time and never steps back down while pressure continues.
  """

  alias TalesForge.Characters.Mind.Moves
  alias TalesForge.Characters.Postures

  @strategies Postures.strategies()

  # The ladder of each starting strategy: rung 0 is the start.
  @ladders %{
    "deny" => ["deny", "obfuscate", "threaten_quietly"],
    "deflect" => ["deflect", "stall", "threaten_quietly"],
    "bargain" => ["bargain"]
  }

  @typedoc "The pressure count, the new trust and the move kind of this turn."
  @type turn :: {non_neg_integer(), float(), Moves.kind()}

  @doc "The saved pressure count, or 0."
  @spec pressure_of(map()) :: non_neg_integer()
  def pressure_of(%{"mind_pressure" => n}) when is_integer(n) and n >= 0, do: n
  def pressure_of(_runtime), do: 0

  @doc "The pressure count after a turn of `kind`."
  @spec next_pressure(non_neg_integer(), Moves.kind()) :: non_neg_integer()
  def next_pressure(pressure, kind) do
    cond do
      Moves.pressing?(kind) -> pressure + 1
      kind in [:polite, :helpful] -> 0
      true -> pressure
    end
  end

  @doc "The strategy for this turn, from the posture, the last strategy and the turn."
  @spec pick(map(), String.t() | nil, turn()) :: String.t()
  # `confess` comes only from a posture whose starting strategy is `confess`.
  def pick(%{strategy: "confess"}, _previous, _turn), do: "confess"

  # A polite or helpful turn eases off: a lead (`test`), a stall or a bargain.
  def pick(posture, previous, {_pressure, trust, kind}) when kind in [:polite, :helpful] do
    cond do
      bargain?(posture, previous) -> "bargain"
      trust <= -0.4 -> "stall"
      trust >= 0.5 -> "bargain"
      true -> "test"
    end
  end

  def pick(posture, previous, {pressure, trust, kind}) do
    start = posture.strategy

    cond do
      # A trusted bargain never steps down into denial.
      bargain?(posture, previous) -> "bargain"
      Moves.pressing?(kind) or pressure > 0 -> climb(start, previous, {pressure, trust, kind})
      start in @strategies -> start
      trust < 0.0 -> "stall"
      true -> "test"
    end
  end

  @doc "The saved strategy when it is valid, else the starting strategy of the posture."
  @spec saved(String.t() | nil, map(), float()) :: String.t()
  def saved(strategy, _posture, _trust) when strategy in @strategies, do: strategy
  def saved(_other, %{strategy: start}, _trust) when start in @strategies, do: start
  def saved(_other, _posture, trust), do: if(trust < 0.0, do: "stall", else: "test")

  defp bargain?(posture, previous), do: previous == "bargain" or posture.strategy == "bargain"

  # Steps up the ladder one rung at a time with the pressure count, and never
  # steps back down while pressure continues.
  defp climb(start, previous, {pressure, trust, kind}) do
    ladder = Map.get(@ladders, start) || fallback_ladder(trust, kind)
    top = length(ladder) - 1
    held = rung_of(ladder, previous)
    target = min(max(pressure - 1, 0), top)
    rung = (held + 1) |> min(target) |> max(held) |> max(0) |> min(top)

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
