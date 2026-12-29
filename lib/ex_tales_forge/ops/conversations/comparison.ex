defmodule TalesForge.Ops.Conversations.Comparison do
  @moduledoc """
  Pairs the Left and Right conversation lines and collects the fact check flags for each pair.
  """

  alias TalesForge.Ops.Conversations.FactCheck
  alias TalesForge.Ops.Conversations.LineGuard

  @spec comparison_rows(map()) :: [{map() | nil, map() | nil, [String.t()]}]
  def comparison_rows(%{left_conversation: left, right_conversation: right}) do
    left_offers = FactCheck.offers(left.setups)
    right_offers = FactCheck.offers(right.setups)

    for {l, r} <- pairs(left.lines, right.lines) do
      {l, r, LineGuard.flags("Left", l, left_offers) ++ LineGuard.flags("Right", r, right_offers)}
    end
  end

  defp pairs([], []), do: []

  defp pairs(left, right) do
    [{List.first(left), List.first(right)} | pairs(Enum.drop(left, 1), Enum.drop(right, 1))]
  end
end
