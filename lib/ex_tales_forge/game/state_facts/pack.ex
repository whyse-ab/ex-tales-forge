defmodule TalesForge.Game.StateFacts.Pack do
  @moduledoc """
  The coins and pack facts on `TalesForge.Game.StateFacts`.
  """

  alias TalesForge.Game.PlayPanel

  @doc "One fact as text: the coins (`0g 1s 2c`) or the pack (`rope, torch (3)` or `empty`)."
  @spec fact(TalesForge.Game.StateFacts.t(), :coins | :pack) :: String.t()
  def fact(%{coins: coins}, :coins), do: PlayPanel.format_coins(coins)
  def fact(%{inventory: []}, :pack), do: "empty"
  def fact(%{inventory: items}, :pack), do: Enum.map_join(items, ", ", &item/1)

  defp item(%{"name" => name, "quantity" => 1}), do: name
  defp item(%{"name" => name, "quantity" => n}), do: "#{name} (#{n})"
end
