defmodule TalesForge.Game.GavinClarifyOfferReplayTest do
  @moduledoc """
  #832: a clarify turn leads somewhere. Replays turns 2 and 3 of Gavin's prod
  game (`test/fixtures/turn_replay/gavin_c99e15c0.json`). Turn 2 is a clarify
  of a buy: nothing moves, and the ale and the stew Gavin named become one
  open offer at Brenna's stock prices. Turn 3's "yes supper" accepts it: the
  game checks the open offer first, then Jev's accept is the purchase, and
  the server books both items, 7c in all, from Gavin to Brenna.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Characters.Roster
  alias TalesForge.Game.Intent.Clarify
  alias TalesForge.Game.Processor
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Structs.IntentExtraction
  alias TalesForge.Game.Structs.SingleAction
  alias TalesForge.Game.Trade.Inventory

  @fixture Path.expand("../../fixtures/turn_replay/gavin_c99e15c0.json", __DIR__)

  setup do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    fixture = @fixture |> File.read!() |> Jason.decode!()
    %{fixture: fixture, session: session(fixture)}
  end

  test "turn 2 opens the ale and stew offer; turn 3's yes books both, 7c to Brenna", %{
    fixture: fixture,
    session: session
  } do
    [t2, t3] = fixture["turns"]
    start = books(session.id)
    brenna_start = brenna_copper(session.id)

    play(session.id, t2)

    assert books(session.id) == start, "the clarify turn moved goods or coins"

    assert %{
             "giver" => "innkeep",
             "item" => nil,
             "price" => 7,
             "options" => [],
             "items" => [
               %{"item" => %{"id" => "ale_mug"}, "price" => 2},
               %{"item" => %{"id" => "stew_bowl"}, "price" => 5}
             ]
           } = offer = open_offer(session.id)

    # The two-step reply rule: with the offer open, Jev's clear accept acts
    # even though its action read (buy 0.60 / speak 0.34) is in the clarify band.
    assert Clarify.decide(%Clarify.Input{
             reading: turn3_reading(t3),
             band: :clarify,
             words: t3["text"],
             context: %{"open_offer" => offer}
           }) == :act

    play(session.id, t3)

    {coins, ale, stew} = start
    assert books(session.id) == {coins - 7, ale - 1, stew - 1}
    assert brenna_copper(session.id) == brenna_start + 7
    assert open_offer(session.id) == nil
  end

  defp play(session_id, step) do
    stub_llm(fn
      :gm, _user, _system ->
        %{"narrative" => step["gm_stub"], "context_summary" => "", "npc_memory_updates" => []}

      _kind, _user, _system ->
        :default
    end)

    assert {:ok, _} = Processor.run(session_id, {step["text"], step["player_action"]}),
           "Gavin turn #{step["turn"]}"
  end

  # Jev's turn 3 read as `Clarify` reads it, with its answer to the open offer.
  defp turn3_reading(%{"recorded_intent" => intent}) do
    probs = Map.new(intent["top2"], fn [label, p] -> {String.to_existing_atom(label), p} end)

    offer =
      Map.new(intent["offer_probabilities"], fn {k, p} -> {String.to_existing_atom(k), p} end)

    %{
      action: :buy,
      target: intent["target"],
      confidence: probs.buy,
      top2: Map.keys(probs) |> Enum.sort_by(&(-probs[&1])),
      action_probabilities: probs,
      offer_answer: String.to_existing_atom(intent["offer_answer"]),
      offer_pick: nil,
      probabilities: %{action: probs, offer_answer: offer},
      extraction: %IntentExtraction{
        overall_intent: "",
        actions: [%SingleAction{action_type: :buy, target: intent["target"], parameters: %{}}]
      }
    }
  end

  defp session(fixture) do
    {:ok, created} =
      Sessions.create_session(%{name: "Gavin replay", adventure_id: fixture["adventure_id"]})

    session = Sessions.get_session!(created.id)
    %{"innkeep" => brenna} = Roster.traders(session.id, ["innkeep"])
    :ok = Roster.put_inventories(session.id, [%{brenna | inventory: fixture["brenna_stock"]}])

    character = Map.put(session.world_state["character"], "location_id", fixture["location_id"])

    world =
      Map.merge(session.world_state, %{
        "character" => character,
        "location_id" => fixture["location_id"]
      })

    session |> GameSession.changeset(%{world_state: world}) |> save_session!()
  end

  # Gavin's copper, and Brenna's ale and stew.
  defp books(session_id) do
    %{"innkeep" => brenna} = Roster.traders(session_id, ["innkeep"])
    character = Sessions.get_session!(session_id).world_state["character"]

    {Inventory.coin_total_copper(character["coins"]), quantity(brenna, "ale_mug"),
     quantity(brenna, "stew_bowl")}
  end

  defp quantity(trader, id),
    do: Enum.find_value(trader.inventory, 0, &(&1["id"] == id && &1["quantity"]))

  defp brenna_copper(session_id) do
    %{"innkeep" => brenna} = Roster.traders(session_id, ["innkeep"])
    Inventory.coin_total_copper(brenna.coins)
  end

  defp open_offer(session_id), do: Sessions.get_session!(session_id).world_state["open_offer"]
end
