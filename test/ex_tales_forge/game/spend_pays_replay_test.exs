defmodule TalesForge.Game.SpendPaysReplayTest do
  @moduledoc """
  Card B: a payment (tip, bribe, toll) reaches the person paid. Gorim
  Stonehand (`test/fixtures/turn_replay/gorim_c716026a.json`, start state)
  pays Brenna: his coins leave and hers grow by the same sum (playtest
  8a9dbde9: "a 2c payment nobody received"). A payment with no one present to
  take it moves nothing and costs no game time, like a refused move.
  """
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.TurnProcessor
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.GameSession
  alias TalesForge.Turn.Trade.Inventory

  @fixture Path.expand("../../fixtures/turn_replay/gorim_c716026a.json", __DIR__)

  setup do
    stub_llm(fn _kind, _user, _system -> :default end)
    on_exit(fn -> System.put_env("LLM_PROVIDER", "mock") end)
    %{session: gorim_session()}
  end

  test "Gorim tips Brenna 7c: 1 gold becomes 49s 3c, her 2 gold become 2g 7c, her stock stays", %{
    session: session
  } do
    stock_before = purse_and_stock(session.id, "innkeep") |> elem(1)

    assert {:ok, _} =
             TurnProcessor.run(session.id, {"I tip Brenna 7 copper.", spend("innkeep", 7)})

    assert Inventory.coin_total_copper(gorim(session.id)["coins"]) == 493
    assert gorim(session.id)["coins"] == %{"silver" => 49, "copper" => 3}
    assert {%{"gold" => 2, "copper" => 7} = purse, stock} = purse_and_stock(session.id, "innkeep")
    assert Inventory.coin_total_copper(purse) == 1007
    assert stock == stock_before
  end

  test "a refused payment moves no coin and no game time", %{session: session} do
    before = {gorim(session.id)["coins"], purses(session.id), tick(session.id)}

    for {text, action} <- [
          {"I bribe the prospector.", spend("prospector", 7)},
          {"I pay the toll.", spend(nil, 7)},
          {"I tip Brenna 900 copper.", spend("innkeep", 900)}
        ] do
      assert {:ok, _} = TurnProcessor.run(session.id, {text, action}), text
      assert {gorim(session.id)["coins"], purses(session.id), tick(session.id)} == before, text
    end
  end

  defp spend(target, amount) do
    %{
      "overall_intent" => "pay",
      "action" => %{
        "action_type" => "spend",
        "target" => target,
        "parameters" => %{"amount_copper" => amount}
      },
      "deferred_actions" => [],
      "confidence" => 0.9
    }
  end

  defp gorim_session do
    fixture = @fixture |> File.read!() |> Jason.decode!()

    {:ok, created} =
      GameSessions.create_session(%{name: "Gorim spend", adventure_id: fixture["adventure_id"]})

    session = GameSessions.get_session!(created.id)
    start = fixture["start"]

    character =
      Map.merge(session.world_state["character"], %{
        "coins" => start["coins"],
        "inventory" => start["inventory"],
        "location_id" => fixture["location_id"]
      })

    world =
      Map.merge(session.world_state, %{
        "character" => character,
        "location_id" => fixture["location_id"]
      })

    session |> GameSession.changeset(%{world_state: world}) |> save_session!()
  end

  defp gorim(session_id), do: GameSessions.get_session!(session_id).world_state["character"]
  defp tick(session_id), do: GameSessions.get_session!(session_id).world_state["world_tick"]

  defp purse_and_stock(session_id, slug) do
    Repo.one!(
      from(c in TalesForge.Characters.Schemas.GameCharacter,
        where: c.game_session_id == ^session_id and c.slug == ^slug,
        select: {c.coins, c.inventory}
      )
    )
  end

  defp purses(session_id) do
    Repo.all(
      from(c in TalesForge.Characters.Schemas.GameCharacter,
        where: c.game_session_id == ^session_id,
        select: {c.slug, c.coins},
        order_by: c.slug
      )
    )
  end
end
