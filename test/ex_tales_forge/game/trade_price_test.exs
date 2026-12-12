defmodule TalesForge.Game.TradePriceTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.{Catalogue, Inventory, Offer}

  doctest TalesForge.Game.AskingPrice

  alias TalesForge.Game.Schemas.SingleAction
  alias TalesForge.GameCharacter.{Relationships, Roster}
  alias TalesForge.GameSessions

  setup do
    {:ok, session} = GameSessions.create_session(%{name: "Price", adventure_id: "tin_valley"})
    session = GameSessions.get_session!(session.id)

    %{"innkeep" => brenna} = Roster.traders(session.id, ["innkeep"])
    stock = [%{"id" => "rope", "name" => "Rope", "price_copper" => 25, "quantity" => 3}]
    :ok = Roster.put_inventories(session.id, [%{brenna | inventory: stock}])
    %{session: session}
  end

  defp buy,
    do: %SingleAction{action_type: :buy, target: "innkeep", parameters: %{"item_id" => "rope"}}

  defp copper(world), do: Inventory.coin_total_copper(world["character"]["coins"])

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

  # Issue 856: the score has one store, the fact. A change of the fact alone
  # changes the price and the gift refusal. The traders are read once, before
  # the change, so no copy of the score can carry the old number.
  test "a change of the fact alone changes the asking price and the gift refusal", %{
    session: session
  } do
    traders = Roster.traders(session.id, ["innkeep"])
    world = session.world_state

    refuses? = fn ->
      session.id |> Roster.notice_profiles(["guild_steward"]) |> hd() |> Catalogue.refuses_gift?()
    end

    assert {:ok, %Offer{price: 25}} = Inventory.offer(world, traders, buy())
    assert refuses?.()

    {:ok, _} = Relationships.put(session.id, "innkeep", 0.5)
    {:ok, _} = Relationships.put(session.id, "guild_steward", 0.5)

    assert {:ok, %Offer{price: 23}} = Inventory.offer(world, traders, buy())
    refute refuses?.()
  end
end
