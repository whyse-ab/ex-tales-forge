defmodule TalesForge.Game.Chronicle.Start.GoodsTest do
  @moduledoc "#854: every adventure item is in the catalogue, and unknown item ids are refused."
  use TalesForge.DataCase, async: true

  @moduletag :capture_log

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Start.Goods
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Adventures

  describe "starting adventures" do
    test "starting Swords of Tin Valley gives the player character its five items with catalogue values" do
      catalogue = Map.new(Characters.item_catalogue(), &{&1["id"], &1})

      {:ok, session} =
        Sessions.create_session(%{name: "Tin Valley items", adventure_id: "tin_valley"})

      _started = Chronicle.run(session.id, :start)
      rows = Chronicle.load(session.id)
      player = Cast.player(session.id)
      items = Chronicle.inventory(rows, player)

      expected = ~w(travel_cloak hunting_knife oilskin_tool_roll tally_book hemp_cord)
      assert Enum.map(items, & &1.id) == expected

      for item <- items do
        assert Facts.value(rows, item.id) == catalogue[item.id]["copper_value"], item.id
      end
    end

    test "starting each adventure in priv/adventures/ books only catalogue items" do
      known = MapSet.new(Characters.item_catalogue(), & &1["id"])

      for adventure <- Adventures.list() do
        {:ok, session} =
          Sessions.create_session(%{name: adventure.title, adventure_id: adventure.id})

        _started = Chronicle.run(session.id, :start)
        rows = Chronicle.load(session.id)
        people = Facts.people(rows)

        items =
          Enum.flat_map(people, fn who ->
            Chronicle.inventory(rows, who) ++ Facts.stock(rows, who)
          end)

        assert items != [], "expected starting items for #{adventure.id}"

        for item <- items do
          assert MapSet.member?(known, item.id),
                 "#{adventure.id}: unknown item #{inspect(item.id)}"
        end
      end
    end
  end

  describe "of/3 unknown items" do
    test "refuses an inventory item whose id is not in the catalogue, naming item and character" do
      definition = %{"inventory" => [%{"id" => "moon_cheese", "quantity" => 1}]}

      error =
        assert_raise ArgumentError, fn ->
          Goods.of(definition, "wanderer", "wanderer")
        end

      assert error.message =~ "moon_cheese"
      assert error.message =~ "wanderer"
    end

    test "refuses a seller stock item whose id is not in the catalogue, naming item and character" do
      definition = %{"stock" => [%{"id" => "ghost_ale", "quantity" => 2, "price_copper" => 4}]}

      error =
        assert_raise ArgumentError, fn ->
          Goods.of(definition, "merchant", "merchant_stock")
        end

      assert error.message =~ "ghost_ale"
      assert error.message =~ "merchant"
    end
  end
end
