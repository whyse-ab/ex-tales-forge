defmodule TalesForge.Turn.Trade.TradeTest do
  @moduledoc """
  A trade is one operation (Fredrik's rule, 2026-10-18): the item and its
  price change places between the two characters, both or neither, only
  when both accept, and nothing is made or lost. The GM narrates only the
  outcome the server decided.

  Gentry's playtest sessions on 2026-10-18: 643b8031 (after #446, a cloak
  sold for nothing) and 3d9788e0 (after #466: T7 "I buy a mug of ale from
  Brenna and pay her", T8 "I sell the mug of ale back to Brenna Holt", which
  the server made while the story refused it).
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Characters
  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Characters.Roster
  alias TalesForge.Repo
  alias TalesForge.Turn.Adapters
  alias TalesForge.Turn.Board
  alias TalesForge.Turn.Context
  alias TalesForge.Turn.Intent
  alias TalesForge.Turn.Processor
  alias TalesForge.Turn.Schemas.GameSession
  alias TalesForge.Turn.Sessions
  alias TalesForge.Turn.Structs.GMStructuredResponse
  alias TalesForge.Turn.Structs.HandlerResult
  alias TalesForge.Turn.Structs.IntentExtraction
  alias TalesForge.Turn.Structs.PlayerAction
  alias TalesForge.Turn.Structs.SingleAction
  alias TalesForge.Turn.Trade.Inventory
  alias TalesForge.Turn.Trade.Trade
  alias TalesForge.World.Crossroads

  doctest TalesForge.Turn.Trade.Trade
  doctest TalesForge.Turn.Board, only: [trade_outcome: 2]

  @cloak %{"id" => "travel_cloak", "name" => "Travel Cloak", "quantity" => 1}
  @ale %{"id" => "ale_mug", "name" => "Mug of Ale", "quantity" => 1}

  describe "Trade.execute/1" do
    setup do
      brenna = %GameCharacter{
        slug: "innkeep",
        name: "Brenna Holt",
        coins: %{"silver" => 10},
        inventory: [Map.merge(@ale, %{"price_copper" => 2, "quantity" => 5})]
      }

      aric = %GameCharacter{
        name: "Aric",
        coins: %{"copper" => 9},
        inventory: [Map.put(@cloak, "copper_value", 40)]
      }

      {:ok, brenna: brenna, aric: aric}
    end

    test "a sale and a purchase are the same trade", %{brenna: brenna, aric: aric} do
      assert {:ok, %Trade{giver: aric, receiver: brenna} = sold} =
               Trade.execute(%Trade{giver: aric, receiver: brenna, item: @cloak, price: 40})

      assert copper(aric) == 49
      assert copper(brenna) == 60
      assert Inventory.item_quantity(brenna.inventory, "travel_cloak") == 1
      assert_same_wealth([sold.giver, sold.receiver], [aric, brenna])

      assert {:ok, %Trade{receiver: back}} =
               Trade.execute(%Trade{giver: brenna, receiver: aric, item: @cloak, price: 40})

      assert copper(back) == 9
      assert Inventory.item_quantity(back.inventory, "travel_cloak") == 1
    end

    test "a receiver who cannot pay, a giver without the item, no price or a refusal: nothing moves",
         %{brenna: brenna, aric: aric} do
      poor = %{brenna | coins: %{"copper" => 39}}

      assert {:error, "Brenna Holt cannot pay 40c for Travel Cloak."} =
               Trade.execute(%Trade{giver: aric, receiver: poor, item: @cloak, price: 40})

      assert {:error, "Aric has no Mug of Ale to give."} =
               Trade.execute(%Trade{giver: aric, receiver: brenna, item: @ale, price: 2})

      assert {:error, "No price for Travel Cloak: nothing changed hands."} =
               Trade.execute(%Trade{giver: aric, receiver: brenna, item: @cloak, price: 0})

      picky = %{brenna | runtime: %{"buys" => ["ale_mug"]}}

      assert {:error, "Brenna Holt does not buy Travel Cloak."} =
               Trade.execute(%Trade{giver: aric, receiver: picky, item: @cloak, price: 40})

      sulking = %{
        brenna
        | runtime: %{"refuses_trade" => "Brenna Holt refuses to trade with you."}
      }

      assert {:error, "Brenna Holt refuses to trade with you."} =
               Trade.execute(%Trade{giver: sulking, receiver: aric, item: @ale, price: 2})
    end
  end

  describe "the inventory step" do
    test "a buy names what is for sale when the item is not" do
      world = Crossroads.default_world_state()

      brenna = %GameCharacter{
        slug: "innkeep",
        name: "Brenna Holt",
        inventory: [Map.put(@ale, "price_copper", 2)]
      }

      bread = %SingleAction{
        action_type: :buy,
        target: "innkeep",
        parameters: %{"npc_id" => "innkeep"}
      }

      assert {:error, "That is not sold here. For sale: Mug of Ale (2c)."} =
               Inventory.apply_transaction(world, %{"innkeep" => brenna}, bread)
    end
  end

  # The whole turn (Processor.run/3: intent → rules → board → prompt →
  # GM → store) with a stubbed GM, against the traders as the Tin Valley
  # pack seeds them: Brenna Holt with a cask of 72 servings of Ale at 2c,
  # served in a mug she lends, a purse of 2 gold (1000c) and `buys: []`;
  # in the inn world, Hilde Brask the smith, who buys blades, with a purse
  # of 1 gold (500c).
  describe "a trade in a whole turn" do
    setup do
      {:ok, session} = Sessions.create_session(%{name: "Trade", adventure_id: "tin_valley"})
      session = Sessions.get_session!(session.id)
      %{"innkeep" => brenna, "smith" => hilde} = Roster.traders(session.id, ["innkeep", "smith"])

      assert Inventory.item_quantity(brenna.inventory, "ale_mug") == 72
      assert copper(brenna) == 1000

      assert Map.delete(brenna.runtime, "catalogue") == %{
               "buys" => [],
               "lends" => ["mug"],
               "relationship_score" => 0.0,
               "serves" => ["ale_mug", "stew_bowl", "bread_cheese"]
             }

      assert copper(hilde) == 500

      assert Map.delete(hilde.runtime, "catalogue") == %{
               "buys" => ["hunting_knife", "spearhead", "short_sword"],
               "relationship_score" => 0.0
             }

      {:ok, session: session}
    end

    # Issue #847, session c1b90ed0 turn 2: Jev put the item in the target.
    test "#847: the item in the target is bought from its seller on the first request",
         %{session: session} do
      before = wealth(session, "innkeep")

      action = %{
        "action_type" => "buy",
        "target" => "stew_bowl",
        "parameters" => %{"price_copper" => 5}
      }

      {prompt, saved} =
        play(session, "that stew sounds nice, I'll have some of that please", action, "innkeep")

      assert prompt =~ "The server made this trade: bought 1x stew_bowl for 5c."
      assert copper(saved.player) == copper(before.player) - 5
      assert copper(saved.trader) == copper(before.trader) + 5

      assert Inventory.item_quantity(saved.trader.inventory, "stew_bowl") ==
               Inventory.item_quantity(before.trader.inventory, "stew_bowl") - 1
    end

    test "#847: a refused buy moves nothing, and the GM is told no trade and no handover",
         %{session: session} do
      before = wealth(session, "innkeep")
      action = %{"action_type" => "buy", "target" => "roast_pheasant", "parameters" => %{}}

      {prompt, saved} = play(session, "I'll have the roast pheasant, please.", action, "innkeep")

      assert saved.player["coins"] == before.player["coins"]
      assert saved.player["inventory"] == before.player["inventory"]
      assert saved.trader.inventory == before.trader.inventory
      assert saved.trader.coins == before.trader.coins
      assert prompt =~ "The server refused this trade: That is not sold here."
      assert prompt =~ "No item and no coins changed hands; narrate no payment and no handover"
    end

    test "T7: a serving of ale is drunk there: Brenna is paid and her cask goes down",
         %{session: session} do
      before = wealth(session, "innkeep")

      {prompt, saved} =
        play(session, "I buy a mug of ale from Brenna and pay her.", buy("ale_mug"), "innkeep")

      assert copper(saved.player) == copper(before.player) - 2
      assert carried(saved.player) == carried(before.player)
      refute Enum.any?(saved.player["inventory"], &(&1["id"] == "ale_mug"))
      assert copper(saved.trader) == 1002
      assert Inventory.item_quantity(saved.trader.inventory, "ale_mug") == 71
      assert copper(saved.player) + copper(saved.trader) == copper(before.player) + 1000
      assert prompt =~ "The server made this trade: bought 1x ale_mug for 2c."
    end

    for {what, item_id, reason} <- [
          {"the mug", "ale_mug",
           "The mug is Brenna Holt's, lent with the drink; it is not for sale."},
          {"the ale", "ale", "Brenna Holt does not buy 'ale'."}
        ] do
      test "T8: selling #{what} back to Brenna is refused, nothing changes, and the GM is told",
           %{session: session} do
        bought(session)
        before = session.id |> Sessions.get_session!() |> wealth("innkeep")
        row = npc_row(session, "innkeep")

        {prompt, saved} =
          play(
            session,
            "I sell #{unquote(what)} back to Brenna Holt.",
            sell(unquote(item_id)),
            "innkeep"
          )

        assert saved.player["inventory"] == before.player["inventory"]
        assert saved.player["coins"] == before.player["coins"]
        assert saved.trader.inventory == before.trader.inventory
        assert npc_row(session, "innkeep").coins == row.coins
        assert npc_row(session, "innkeep").inventory == row.inventory
        assert prompt =~ "The server refused this trade: #{unquote(reason)}"
        assert prompt =~ "narrate no payment and no handover"
      end
    end

    test "a sale to a trader who buys the item pays the character", %{session: session} do
      session = session |> at_smithy() |> value("hunting_knife", 15)
      before = wealth(session, "smith")

      {prompt, saved} =
        play(
          session,
          "I sell my hunting knife to Hilde.",
          sell("hunting_knife", "smith"),
          "smith"
        )

      assert copper(saved.player) == copper(before.player) + 15
      assert Inventory.item_quantity(saved.player["inventory"], "hunting_knife") == 0
      assert Inventory.item_quantity(saved.trader.inventory, "hunting_knife") == 4
      assert copper(saved.trader) == 485
      assert totals(saved) == totals(before)
      assert prompt =~ "The server made this trade: sold 1x hunting_knife for 15c."
    end

    test "an NPC who cannot afford it refuses, and nothing changes", %{session: session} do
      session = session |> at_smithy() |> value("hunting_knife", 15)
      put_npc(session, "smith", fn _row -> %{coins: %{"copper" => 14}} end)
      before = wealth(session, "smith")

      {prompt, saved} =
        play(
          session,
          "I sell my hunting knife to Hilde.",
          sell("hunting_knife", "smith"),
          "smith"
        )

      assert saved.player["inventory"] == before.player["inventory"]
      assert saved.player["coins"] == before.player["coins"]
      assert saved.trader.inventory == before.trader.inventory
      assert npc_row(session, "smith").coins == %{"copper" => 14}

      assert prompt =~
               "The server refused this trade: Hilde Brask cannot pay 15c for hunting knife."
    end

    test "T11 (session 8a9dbde9): a knife with no value sells at Hilde's own price",
         %{session: session} do
      session = at_smithy(session)
      before = wealth(session, "smith")

      {prompt, saved} =
        play(
          session,
          "I sell my hunting knife to Hilde Brask.",
          sell("hunting_knife", "smith"),
          "smith"
        )

      assert copper(saved.player) == copper(before.player) + 15
      assert copper(saved.trader) == copper(before.trader) - 15
      assert Inventory.item_quantity(saved.trader.inventory, "hunting_knife") == 4
      assert prompt =~ "The server made this trade: sold 1x hunting_knife for 15c."
    end

    # Case's "castle" case: at the inn, the sale to Hilde (at her forge, not
    # PRESENT) went through. A trade needs both parties in the scene.
    for {what, action} <- [
          {"a sale",
           Macro.escape(%{
             "action_type" => "sell",
             "target" => "smith",
             "parameters" => %{"item_id" => "hunting_knife", "npc_id" => "smith"}
           })},
          {"a purchase",
           Macro.escape(%{
             "action_type" => "buy",
             "target" => "smith",
             "parameters" => %{"item_id" => "spearhead", "npc_id" => "smith"}
           })},
          {"a swap",
           Macro.escape(%{
             "action_type" => "trade",
             "target" => "smith",
             "parameters" => %{
               "counterparty" => "smith",
               "give" => [%{"id" => "hunting_knife", "quantity" => 1}],
               "receive" => [%{"id" => "spearhead", "quantity" => 1}]
             }
           })}
        ] do
      test "#{what} with Hilde while she is not present is refused: nothing moves, no time",
           %{session: session} do
        # A refused trade costs no time (always, since #571).
        session = value(session, "hunting_knife", 15)
        refute "smith" in session.world_state["present_npcs"]
        before = wealth(session, "smith")
        tick = session.world_state["world_tick"]

        {prompt, saved} = play(session, "I deal with Hilde.", unquote(action), "smith")

        assert saved == before

        assert unquote(what) == "a swap" or
                 prompt =~ "The server refused this trade: Hilde Brask isn't here."

        assert Sessions.get_session!(session.id).world_state["world_tick"] == tick
      end
    end

    # Gentry, playtest v392 (session 63094001, T8): "I walk to the smithy and
    # sell my hunting knife to Hilde." read as a sale at the inn: no walk, no
    # sale, and the clock ticked.
    test "move then trade: the character walks to the smithy, then sells to Hilde there",
         %{session: session} do
      session = value(session, "hunting_knife", 15)
      before = wealth(session, "smith")
      walk = ticks_of(session, "I walk to the smithy.", move("smithy"))

      {prompt, saved} =
        play(
          session,
          "I walk to the smithy and sell my hunting knife to Hilde.",
          read(
            session,
            "I walk to the smithy and sell my hunting knife to Hilde.",
            sell("hunting_knife", "smith")
          ),
          "smith"
        )

      world = Sessions.get_session!(session.id).world_state
      assert world["location_id"] == "smithy"
      assert Inventory.item_quantity(saved.player["inventory"], "hunting_knife") == 0
      assert copper(saved.player) == copper(before.player) + 15
      assert totals(saved) == totals(before)
      assert world["world_tick"] == session.world_state["world_tick"] + walk + 1
      assert prompt =~ "The server made this trade: sold 1x hunting_knife for 15c."
    end

    test "move then trade to a place that does not exist: no walk, items conserved",
         %{session: session} do
      session = value(session, "hunting_knife", 15)
      before = wealth(session, "smith")

      {_prompt, saved} =
        play(
          session,
          "I walk to the castle and sell my hunting knife to Hilde.",
          read(
            session,
            "I walk to the castle and sell my hunting knife to Hilde.",
            sell("hunting_knife", "smith")
          ),
          "smith"
        )

      world = Sessions.get_session!(session.id).world_state
      assert world["location_id"] == session.world_state["location_id"]
      assert totals(saved) == totals(before)
    end

    test "a turn with no move and a refused trade costs no time", %{session: session} do
      before = wealth(session, "innkeep")

      {prompt, saved} =
        play(session, "I sell my hunting knife to Brenna.", sell("hunting_knife"), "innkeep")

      assert saved == before
      assert prompt =~ "The server refused this trade"
      world = Sessions.get_session!(session.id).world_state
      assert world["world_tick"] == session.world_state["world_tick"]
    end

    # Fredrik's rule (2026-10-22): a price the player names trades at once
    # when it is at least as good for the trader, else her price stays an
    # open offer the player can accept. Gentry a1c02a9, session 89bfac5d T9.
    test "T9 (89bfac5d): 'sell my hunting knife to Hilde for 12 copper' sells it for 12c",
         %{session: session} do
      session = at_hilde(session)
      before = wealth(session, "smith")

      text =
        "I offer to sell Hilde my hunting knife for 12 copper. She agrees and I hand it over for 12 copper."

      {prompt, saved} = play(session, text, named(sell("hunting_knife", "smith"), 12), "smith")

      assert copper(saved.player) == copper(before.player) + 12
      assert copper(saved.trader) == copper(before.trader) - 12
      assert Inventory.item_quantity(saved.player["inventory"], "hunting_knife") == 0
      assert Inventory.item_quantity(saved.trader.inventory, "hunting_knife") == 4
      assert totals(saved) == totals(before)
      assert prompt =~ "The server made this trade: sold 1x hunting_knife for 12c."
    end

    for named <- [15, 10] do
      test "a sale at #{named}c, at or below Hilde's 15c, is made at #{named}c", %{
        session: session
      } do
        session = at_hilde(session)
        before = wealth(session, "smith")

        {prompt, saved} =
          play(
            session,
            "I sell my knife for #{unquote(named)}c.",
            named(sell("hunting_knife", "smith"), unquote(named)),
            "smith"
          )

        assert copper(saved.player) == copper(before.player) + unquote(named)
        assert totals(saved) == totals(before)
        assert prompt =~ "sold 1x hunting_knife for #{unquote(named)}c"
      end
    end

    test "a sale at 20c, above Hilde's 15c, leaves her price open; accepting it sells at 15c",
         %{session: session} do
      session = at_hilde(session)
      before = wealth(session, "smith")
      tick = session.world_state["world_tick"]

      {prompt, saved} =
        play(
          session,
          "I sell my knife for 20 copper.",
          named(sell("hunting_knife", "smith"), 20),
          "smith"
        )

      assert saved == before
      world = Sessions.get_session!(session.id).world_state
      assert world["world_tick"] == tick
      assert %{"receiver" => "smith", "price" => 15} = world["open_offer"]
      assert prompt =~ "the trader's price stands: Hilde Brask buys hunting knife for 15c."

      accept = %{
        "overall_intent" => "Fine, fifteen it is.",
        "action" => %{"action_type" => "speak", "target" => "smith", "parameters" => %{}},
        "offer_answer" => "accept"
      }

      {prompt, saved} = play(session, "Fine, fifteen it is.", accept, "smith")
      assert copper(saved.player) == copper(before.player) + 15
      assert totals(saved) == totals(before)
      assert prompt =~ "sold 1x hunting_knife for 15c"
      refute Sessions.get_session!(session.id).world_state["open_offer"]
    end

    test "a buy at or above her price is made at it; below, her price is quoted and nothing moves",
         %{session: session} do
      session = at_hilde(session)
      before = wealth(session, "smith")

      spear = fn price ->
        named(
          %{
            "action_type" => "buy",
            "target" => "smith",
            "parameters" => %{"item_id" => "spearhead", "npc_id" => "smith"}
          },
          price
        )
      end

      tick = session.world_state["world_tick"]

      {prompt, saved} = play(session, "I buy a spearhead for 15 copper.", spear.(15), "smith")
      assert saved == before
      assert Sessions.get_session!(session.id).world_state["world_tick"] == tick
      assert prompt =~ "the trader's price stands: Hilde Brask sells Spearhead for 20c."

      {prompt, saved} = play(session, "I buy a spearhead for 25 copper.", spear.(25), "smith")
      assert copper(saved.player) == copper(before.player) - 25
      assert Inventory.item_quantity(saved.player["inventory"], "spearhead") == 1
      assert totals(saved) == totals(before)
      assert prompt =~ "bought 1x spearhead for 25c"
    end

    # Fredrik, 2026-10-22 (Q4 b): her stock price first, then the item's value.
    test "a carried item Hilde also stocks sells at her stock price, not its own value",
         %{session: session} do
      session = session |> at_hilde() |> value("hunting_knife", 30)
      before = wealth(session, "smith")

      {prompt, saved} =
        play(session, "I sell my knife to Hilde.", sell("hunting_knife", "smith"), "smith")

      assert copper(saved.player) == copper(before.player) + 15
      assert prompt =~ "sold 1x hunting_knife for 15c"
    end

    test "a price question is an offer: the GM gets the quote and nothing moves",
         %{session: session} do
      before = wealth(session, "innkeep")

      {prompt, saved} =
        play(session, "How much for a mug of ale, Brenna?", buy(nil), "innkeep")

      assert saved == before
      assert prompt =~ "The server quotes: Brenna Holt sells Ale for 2c"
    end

    test "the mug is not for sale: refused, and nothing moves that turn", %{session: session} do
      before = wealth(session, "innkeep")

      {prompt, saved} = play(session, "I buy the mug itself from Brenna.", buy(nil), "innkeep")

      assert saved == before
      assert prompt =~ "The server refused this trade"
    end
  end

  test "trade_outcome/2 gives the GM a trade that was done" do
    done = %HandlerResult{
      handler: "inventory",
      state_hints: %{"trade" => %{"status" => "done", "detail" => "sold 1x ale_mug for 2c"}}
    }

    assert %HandlerResult{state_hints: %{"trade" => %{"status" => "done"}} = hints} =
             Board.trade_outcome(%HandlerResult{handler: "inventory"}, done)

    refute Map.has_key?(hints, "reason")
  end

  # One turn through Processor.run/3 with the GM stubbed: the per-turn
  # GM prompt, and the player and the trader `npc_id` as saved.
  defp play(%GameSession{id: id}, text, action, npc_id) do
    me = self()

    adapters = %Adapters{
      npc: fn _moment -> [] end,
      stream: fn _id, _chunk -> :ok end,
      gm: fn %TalesForge.AI.LLM.GmTurn{messages: messages} ->
        send(me, {:gm_prompt, List.last(messages).content})
        {:ok, %GMStructuredResponse{narrative: "The trader nods."}}
      end
    }

    player_action =
      case action do
        %{"action" => _} = read -> read
        action -> %{"overall_intent" => text, "action" => action}
      end

    assert {:ok, _payload} =
             Processor.run(id, {text, player_action},
               adapters: adapters,
               flags: %{},
               role: :playtest
             )

    assert_received {:gm_prompt, prompt}
    {prompt, id |> Sessions.get_session!() |> wealth(npc_id)}
  end

  # T7, the mug of ale bought from Brenna.
  defp bought(session),
    do: play(session, "I buy a mug of ale from Brenna and pay her.", buy("ale_mug"), "innkeep")

  # The player action of `text` after the intent step (`Intent.validate_player_action/2`).
  defp read(session, text, action) do
    extraction = %IntentExtraction{
      overall_intent: text,
      actions: [SingleAction.decode(action)],
      primary_index: 0,
      confidence: 1.0
    }

    extraction
    |> Intent.validate_player_action(Context.build_intent_context(session))
    |> PlayerAction.encode()
  end

  defp named(%{"parameters" => params} = action, price),
    do: %{action | "parameters" => Map.put(params, "named_price", price)}

  # The character at Hilde's forge, with her there.
  defp at_hilde(%GameSession{world_state: world} = session) do
    world =
      world
      |> Map.merge(%{"location_id" => "smithy", "present_npcs" => ["smith"]})
      |> put_in(["character", "location_id"], "smithy")

    session |> GameSession.changeset(%{world_state: world}) |> save_session!()
    Sessions.get_session!(session.id)
  end

  defp move(to), do: %{"action_type" => "move", "target" => to, "parameters" => %{}}

  # The ticks a turn of `action` costs, played on a copy of `session`'s start.
  defp ticks_of(session, text, action) do
    {:ok, other} = Sessions.create_session(%{name: "Walk", adventure_id: "tin_valley"})
    other = Sessions.get_session!(other.id)
    play(other, text, action, "smith")

    Sessions.get_session!(other.id).world_state["world_tick"] -
      session.world_state["world_tick"]
  end

  defp buy(nil), do: %{"action_type" => "buy", "target" => "innkeep", "parameters" => %{}}

  defp buy(item_id),
    do: %{"action_type" => "buy", "target" => "innkeep", "parameters" => %{"item_id" => item_id}}

  defp sell(item_id, npc_id \\ "innkeep"),
    do: %{
      "action_type" => "sell",
      "target" => npc_id,
      "parameters" => %{"item_id" => item_id, "npc_id" => npc_id}
    }

  defp wealth(%GameSession{id: id, world_state: world}, npc_id) do
    %{^npc_id => trader} = Roster.traders(id, [npc_id])
    %{player: world["character"], trader: trader}
  end

  # The coins and the count of each item, over the player and the trader.
  defp totals(%{player: player, trader: trader}) do
    items =
      (Inventory.normalize_items(player["inventory"]) ++ trader.inventory)
      |> Enum.group_by(& &1["id"], & &1["quantity"])
      |> Map.new(fn {id, qtys} -> {id, Enum.sum(qtys)} end)

    {copper(player) + copper(trader), items}
  end

  defp assert_same_wealth(after_trade, before_trade),
    do: assert(totals(pair(after_trade)) == totals(pair(before_trade)))

  defp pair([%GameCharacter{} = a, %GameCharacter{} = b]),
    do: %{
      player: GameCharacter.to_sheet(a),
      trader: %{b | inventory: Inventory.normalize_items(b.inventory)}
    }

  defp npc_row(%GameSession{id: id}, slug),
    do: Repo.get_by!(Characters.Schemas.GameCharacter, game_session_id: id, slug: slug)

  defp put_npc(session, slug, changes) do
    row = npc_row(session, slug)
    row |> Ecto.Changeset.change(changes.(row)) |> Repo.update!()
  end

  # The session with the carried item `item_id` worth `copper`.
  defp value(%GameSession{} = session, item_id, copper) do
    world =
      update_in(session.world_state, ["character", "inventory"], fn items ->
        Enum.map(
          items,
          &if(&1["id"] == item_id, do: Map.put(&1, "copper_value", copper), else: &1)
        )
      end)

    session |> GameSession.changeset(%{world_state: world}) |> save_session!()
    Sessions.get_session!(session.id)
  end

  # The character at Hilde's forge, with her there.
  defp at_smithy(%GameSession{world_state: world} = session) do
    world =
      world
      |> Map.merge(%{"location_id" => "smithy", "present_npcs" => ["smith"]})
      |> put_in(["character", "location_id"], "smithy")

    session |> GameSession.changeset(%{world_state: world}) |> save_session!()
    Sessions.get_session!(session.id)
  end

  defp carried(%{"inventory" => inventory}),
    do: Enum.map(inventory, &{&1["id"], &1["quantity"]})

  defp copper(%GameCharacter{coins: coins}), do: Inventory.coin_total_copper(coins)
  defp copper(%{} = sheet), do: Inventory.coin_total_copper(sheet["coins"])
end
