defmodule TalesForge.Turn.Trade.BundleOfferReplayTest do
  @moduledoc """
  Multi-item offer: Gorim Stonehand (`test/fixtures/turn_replay/gorim_c716026a.json`,
  start state) wants the stew and the bread (playtest 8a9dbde9: Brenna quoted
  the stew alone). One offer of both for 7c opens and nothing moves; his
  accept (turn 3's words) pays 7c once and moves both items, never the ale.
  """
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.TurnProcessor
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.GameSession
  alias TalesForge.Turn.Trade.Inventory

  @t2 "how about both the stew and the bread? I smile - my stomach says there is room for both"
  @fixture Path.expand("../../../fixtures/turn_replay/gorim_c716026a.json", __DIR__)

  setup do
    stub_llm(fn _kind, _user, _system -> :default end)
    on_exit(fn -> System.put_env("LLM_PROVIDER", "mock") end)
    %{session: gorim_session()}
  end

  test "Gorim asks for the stew and the bread: one 7c offer, then his yes buys both", %{
    session: session
  } do
    before =
      {gorim(session.id)["coins"], purse_and_stock(session.id, "innkeep"), tick(session.id)}

    assert {:ok, _} =
             TurnProcessor.run(
               session.id,
               {@t2, buy(@t2)}
             )

    assert {gorim(session.id)["coins"], purse_and_stock(session.id, "innkeep")} ==
             {elem(before, 0), elem(before, 1)}

    assert %{"price" => 7, "items" => [%{"item" => %{"id" => "stew_bowl"}}, _]} =
             open_offer(session.id)

    words = "fair enough - here's the 7 coppers with my thanks."

    assert {:ok, _} =
             TurnProcessor.run(session.id, {words, Map.put(buy(words), "offer_answer", "accept")})

    assert Inventory.coin_total_copper(gorim(session.id)["coins"]) == 493
    assert gorim(session.id)["coins"] == %{"silver" => 49, "copper" => 3}
    {purse_before, stock_before} = elem(before, 1)
    {purse, stock} = purse_and_stock(session.id, "innkeep")
    assert Inventory.coin_total_copper(purse) == Inventory.coin_total_copper(purse_before) + 7
    assert quantities(stock, "stew_bowl") == quantities(stock_before, "stew_bowl") - 1
    assert quantities(stock, "bread_cheese") == quantities(stock_before, "bread_cheese") - 1
    assert quantities(stock, "ale_mug") == quantities(stock_before, "ale_mug")
    refute Enum.any?(gorim(session.id)["inventory"], &(&1["id"] in ~w(stew_bowl bread_cheese)))
    assert open_offer(session.id) == nil
  end

  defp buy(text) do
    %{
      "overall_intent" => text,
      "action" => %{"action_type" => "buy", "target" => "innkeep", "parameters" => %{}},
      "deferred_actions" => [],
      "confidence" => 0.9
    }
  end

  defp quantities(stock, id), do: stock |> Enum.find(&(&1.id == id)) |> Map.fetch!(:quantity)
  defp open_offer(session_id), do: GameSessions.get_session!(session_id).world_state["open_offer"]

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
end
