defmodule TalesForge.World.Prices.Margin do
  @moduledoc """
  Trust-driven copper price margins: +20% guarded, 0% neutral, -10% warm.
  """

  @doc """
      iex> TalesForge.World.Prices.Margin.for_trust(10, -0.25)
      12
      iex> TalesForge.World.Prices.Margin.for_trust(10, -0.2)
      12
      iex> TalesForge.World.Prices.Margin.for_trust(10, -0.19)
      10
      iex> TalesForge.World.Prices.Margin.for_trust(10, 0.0)
      10
      iex> TalesForge.World.Prices.Margin.for_trust(10, 0.19)
      10
      iex> TalesForge.World.Prices.Margin.for_trust(10, 0.2)
      9
      iex> TalesForge.World.Prices.Margin.for_trust(10, 0.25)
      9
      iex> TalesForge.World.Prices.Margin.for_trust(5, -0.25)
      6
      iex> TalesForge.World.Prices.Margin.for_trust(5, 0.25)
      5
      iex> TalesForge.World.Prices.Margin.for_trust(1, 0.25)
      1
      iex> TalesForge.World.Prices.Margin.for_trust(0, 0.25)
      1
  """
  @spec for_trust(non_neg_integer(), number()) :: pos_integer()
  def for_trust(base, trust) when is_integer(base) and base >= 0 and is_number(trust) do
    cond do
      trust <= -0.2 -> max(1, div(base * 12 + 5, 10))
      trust >= 0.2 -> max(1, div(base * 9 + 5, 10))
      true -> max(1, base)
    end
  end
end
