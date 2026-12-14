defmodule TalesForge.Turn.Trade.ServedTest do
  @moduledoc """
  Issue #847, session c1b90ed0 turn 4: a buy that the player already paid
  for in this exchange is not booked twice. Pure.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Turn.Structs.{PlayerAction, SingleAction}
  alias TalesForge.Turn.Trade.Served

  @world %{"world_tick" => 37} |> Served.put("stew_bowl") |> Map.put("world_tick", 39)

  defp buy(params, target \\ "innkeep"),
    do: %SingleAction{action_type: :buy, target: target, parameters: params}

  # The words named the item: Jev read the trader and no item.
  defp refusal(world, text, item \\ "stew_bowl", jev \\ buy(%{})) do
    Served.refusal(
      world,
      %PlayerAction{overall_intent: text, action: jev},
      buy(%{"item_id" => item})
    )
  end

  test "the words name the stew that was paid 2 ticks ago: a payment, refused" do
    assert refusal(@world, "Here is for the stew") =~ "already paid"
  end

  test "an order, a later hour or another item is a new buy" do
    assert refusal(@world, "I'll have another stew") == nil
    assert refusal(@world, "I buy a bowl of stew") == nil
    assert refusal(%{@world | "world_tick" => 44}, "for the stew") == nil
    assert refusal(@world, "for the ale", "ale_mug") == nil
    assert refusal(%{"world_tick" => 39}, "for the stew") == nil
  end

  test "an item that Jev named is not read from the words" do
    assert refusal(@world, "for the stew", "stew_bowl", buy(%{"item_id" => "stew_bowl"})) == nil
    assert refusal(@world, "for the stew", "stew_bowl", buy(%{}, "stew_bowl")) == nil
  end
end
