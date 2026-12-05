defmodule TalesForge.CharacterCreation.Derive.Budget do
  @moduledoc """
  The point-buy budget of a creation draft after the player's raises and
  lowers (`TalesForge.CharacterCreation.Derive.budget/2`): the points left and,
  for each stat, why a raise or a lower does not hold now.
  """

  alias TalesForge.CharacterCreation.Adjustments
  alias TalesForge.CharacterCreation.Adjustments.Steps

  @type t :: %{
          left: integer(),
          raise: %{String.t() => Adjustments.reason() | nil},
          lower: %{String.t() => Adjustments.reason() | nil}
        }

  @doc """
  The budget of `base` stats under `limits` (`Steps.limits/0`). `left` is
  negative when overspent; it is not checked here.
  """
  @spec of(map(), Steps.limits()) :: t()
  def of(base, {_modifiers, _range, budget} = limits) do
    %{
      left: budget - (base |> Map.values() |> Enum.sum()),
      raise: blocks(:raise, base, limits),
      lower: blocks(:lower, base, limits)
    }
  end

  defp blocks(kind, base, limits),
    do: Map.new(base, fn {stat, _v} -> {stat, Steps.blocked({kind, stat}, base, limits)} end)
end
