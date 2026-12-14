defmodule TalesForge.Game.Trade.TradePriceTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Trade.Inventory
  alias TalesForge.World.Prices
  alias TalesForge.Game.Trade.Offer

  doctest TalesForge.Game.Trade.AskingPrice

  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Roster
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Sessions

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Price", adventure_id: "tin_valley"})
    session = Sessions.get_session!(session.id)

    %{"innkeep" => brenna} = Roster.traders(session.id, ["innkeep"])
    stock = [%{"id" => "rope", "name" => "Rope", "price_copper" => 25, "quantity" => 3}]
    :ok = Roster.put_inventories(session.id, [%{brenna | inventory: stock}])
    %{session: session}
  end

  defp buy,
    do: %SingleAction{action_type: :buy, target: "innkeep", parameters: %{"item_id" => "rope"}}

  defp copper(world), do: Prices.coin_total_copper(world["character"]["coins"])

  for {score, price} <- [{0.5, 23}, {0.0, 25}, {-0.5, 28}] do
    test "a seller score of #{score} asks #{price}c, and the booked coins match", %{
      session: session
    } do
      {:ok, _} = Relationships.put(session.id, "innkeep", unquote(score))
      traders = Roster.traders(session.id, ["innkeep"])
      world = session.world_state

      assert {:ok, %Offer{price: unquote(price)}} = Inventory.offer(world, traders, buy())

      assert {:ok, bought, _details, [changed]} =
               Inventory.apply_transaction(world, traders, buy())

      assert copper(world) - copper(bought) == unquote(price)
      assert hd(changed.inventory)["price_copper"] == 25
    end
  end
end
