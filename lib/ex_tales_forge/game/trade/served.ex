defmodule TalesForge.Game.Trade.Served do
  @moduledoc """
  A buy that the player already paid for in this exchange is not booked
  twice (#847, session c1b90ed0: the stew paid on turn 2, then "Here is for
  the stew" on turn 4 charged 5c again).

  A booked buy leaves `"last_buy"` in the world: the item and the tick. A
  later buy is refused when Jev named no item, the words named the item of
  `"last_buy"`, the buy is at most `@window` ticks later, and the words are
  a payment ("Here is for the stew"), not an order ("I buy a mug",
  "another stew"). An item that Jev named is the player's own read and is
  booked.
  """

  alias TalesForge.Game.Actions.{PlayerAction, SingleAction}

  # 4 ticks: one hour of game time.
  @window 4

  # Words that order: "I buy a mug", "another stew". A payment has none.
  @order ~r/\b(?:buy|order|have|get|want|take|another|again|more|second|extra)\b/i

  @doc "The world with the booked buy of `item_id` kept as `\"last_buy\"`."
  @spec put(map(), String.t()) :: map()
  def put(world, item_id),
    do: Map.put(world, "last_buy", %{"item_id" => item_id, "tick" => world["world_tick"] || 0})

  @doc """
  The refusal reason for the buy of `player_action` once the words have
  named its item (`named`),
  or nil when it is a new buy. Jev named no item in `player_action`, and the
  words are a payment, not an order.
  """
  @spec refusal(map(), PlayerAction.t(), SingleAction.t()) :: String.t() | nil
  def refusal(world, %PlayerAction{action: asked, overall_intent: text}, %SingleAction{} = named) do
    id = item_id(named)

    with %{"item_id" => ^id, "tick" => tick} <- world["last_buy"],
         true <- id != "" and item_id(asked) == "" and asked.target != id,
         true <- (world["world_tick"] || 0) - tick <= @window,
         false <- Regex.match?(@order, to_string(text)) do
      "You already paid for the #{String.replace(id, "_", " ")}, and nothing more is owed. " <>
        "A second one is a new order."
    else
      _new_buy -> nil
    end
  end

  defp item_id(%SingleAction{parameters: params}),
    do: to_string(Map.get(params || %{}, "item_id") || "")
end
