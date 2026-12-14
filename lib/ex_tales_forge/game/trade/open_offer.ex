defmodule TalesForge.Game.Trade.OpenOffer do
  @moduledoc """
  The session's one open offer in the world state (`world_state["open_offer"]`,
  `TalesForge.Game.Trade.Offer.to_world/1`; `docs/design-trade-offers.md`):
  it opens, is answered, ages and ends here.

  An unclear buy opens one too (#832): when the turn clarifies a buy read
  (`TalesForge.Game.Intent.Clarify`, its `"buy"`), what the player's words
  name of one present trader's priced stock becomes the open offer. One item
  is a single-item offer, items named together are a bundle, and "this or
  that" is a pick-one offer (`TalesForge.Game.Trade.Bundle`). Nothing moves;
  the next words answer it like any open offer.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Structs.PlayerAction
  alias TalesForge.Game.Structs.SingleAction
  alias TalesForge.Game.Trade.Inventory
  alias TalesForge.Game.Trade.Offer

  @doc """
  `world` after `player_action` answered its open offer: an accept is
  already the purchase (`Offer.answered/2`, at the turn's intention), so both
  an accept and a decline close it; any other message ages it. An unclear
  turn (`TalesForge.Game.Intent.Clarify`) keeps it as it is, not aged: the
  person asks what the player meant (leaving, the giver gone or a new offer
  still end it).
  """
  @spec answer(map(), PlayerAction.t()) :: map()
  def answer(world, %PlayerAction{clarify: %{}}), do: world

  def answer(world, %PlayerAction{offer_answer: answer}) when answer in [:accept, :decline],
    do: Map.delete(world, "open_offer")

  def answer(%{"open_offer" => %{} = stored} = world, %PlayerAction{}) do
    case Offer.aged(stored) do
      nil -> Map.delete(world, "open_offer")
      aged -> Map.put(world, "open_offer", aged)
    end
  end

  def answer(world, %PlayerAction{}), do: world

  @doc "`world` without its open offer when the player left its place or its giver is gone."
  @spec expire(map()) :: map()
  def expire(%{"open_offer" => %{} = stored} = world) do
    if Offer.expired?(stored, world), do: Map.delete(world, "open_offer"), else: world
  end

  def expire(world), do: world

  @doc "`world` with `offer` as the session's one open offer, made here, replacing any other."
  @spec put(map(), Offer.t()) :: map()
  def put(world, %Offer{} = offer) do
    place = get_in(world, ["character", "location_id"])
    Map.put(world, "open_offer", Offer.to_world(%{offer | location_id: place}))
  end

  @doc """
  `world` with the offer of the unclear buy of `player_action` open (the
  traders are those of `session_id` present in `world`), else unchanged.
  """
  @spec from_clarify(map(), String.t(), PlayerAction.t()) :: map()
  def from_clarify(world, session_id, %PlayerAction{clarify: %{"buy" => %{} = buy}} = pa) do
    action = SingleAction.decode(buy)
    ids = Inventory.trader_ids(action, Map.get(world, "present_npcs", []))
    traders = Characters.traders(session_id, ids)
    named = Inventory.named_item(action, traders, pa.overall_intent)

    case Inventory.offer(world, traders, named) do
      {:ok, %Offer{} = offer} -> put(world, offer)
      _no_offer -> world
    end
  end

  def from_clarify(world, _session_id, %PlayerAction{}), do: world
end
