defmodule TalesForge.Game.Trade.BargainTest do
  use TalesForge.DataCase, async: false
  alias TalesForge.Characters.{People, Person}

  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Roster
  alias TalesForge.Game.Actions.MechanicalResolution
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Resolution
  alias TalesForge.Game.Rules.Actions
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Trade.Inventory

  doctest TalesForge.Game.Trade.Bargain

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Bargain", adventure_id: "tin_valley"})
    session = Sessions.get_session!(session.id)

    put_stock(session.id, [
      %{"id" => "rope", "name" => "Rope", "price_copper" => 110, "quantity" => 3}
    ])

    {:ok, session: Sessions.get_session!(session.id)}
  end

  # Brenna's stock, written the way a trade writes it (only a trade moves goods).
  defp put_stock(session_id, items) do
    %{"innkeep" => brenna} = Roster.traders(session_id, ["innkeep"])
    :ok = Roster.put_inventories(session_id, [%{brenna | inventory: items}])
  end

  defp buy(session, text, opts) do
    action = %PlayerAction{
      overall_intent: text,
      action: %SingleAction{
        action_type: :buy,
        target: "innkeep",
        parameters: %{"item_id" => "rope"}
      }
    }

    Resolution.resolve(%Resolution{
      session: session,
      character: session.world_state["character"],
      handler: Actions.resolve(action),
      player_action: action,
      mechanical: %MechanicalResolution{},
      opts: opts
    })
  end

  defp copper(board), do: Inventory.coin_total_copper(board.world["character"]["coins"])

  test "a haggle with a low roll lowers the price", %{session: session} do
    before = Inventory.coin_total_copper(session.world_state["character"]["coins"])

    board =
      buy(session, "I buy the rope, but I haggle",
        catalogue_v2: true,
        haggle_rolls: %{"persuasion" => 1}
      )

    paid = before - copper(board)
    assert paid < 110 and paid >= 90
  end

  test "a failed haggle pays the asking price", %{session: session} do
    before = Inventory.coin_total_copper(session.world_state["character"]["coins"])

    board =
      buy(session, "I buy the rope, but I haggle",
        catalogue_v2: true,
        haggle_rolls: %{"persuasion" => 60}
      )

    assert before - copper(board) == 110
  end

  # Issue 856: the haggle starts at the asking price for the buyer. A change of
  # the fact alone moves the start price, and a failed haggle pays it.
  test "a change of the fact alone moves the haggle start price", %{session: session} do
    before = Inventory.coin_total_copper(session.world_state["character"]["coins"])

    haggle = fn ->
      buy(session, "I buy the rope, but I haggle",
        catalogue_v2: true,
        haggle_rolls: %{"persuasion" => 60}
      )
    end

    assert before - copper(haggle.()) == 110

    {:ok, _} = Relationships.put(session.id, "innkeep", 0.5)

    assert before - copper(haggle.()) == 99
  end

  test "with the flag off there is no haggle", %{session: session} do
    before = Inventory.coin_total_copper(session.world_state["character"]["coins"])
    board = buy(session, "I buy the rope, but I haggle", haggle_rolls: %{"persuasion" => 1})
    assert before - copper(board) == 110
  end

  test "a hostile trader refuses the trade", %{session: session} do
    Relationships.put(session.id, "innkeep", -4.0)
    board = buy(session, "I buy the rope", catalogue_v2: true)
    assert [%{"status" => "rejected", "code" => "npc_refused"}] = board.outcome["actions"]
    assert copper(board) == Inventory.coin_total_copper(session.world_state["character"]["coins"])
    assert %Person{} = People.get(session.id, "innkeep")
  end
end
