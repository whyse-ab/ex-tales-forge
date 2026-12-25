defmodule TalesForge.Game.Chronicle.Pricing do
  @moduledoc """
  Trust-driven copper pricing for Chronicle quotes, stock blocks, and buys.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Skills
  alias TalesForge.World

  @spec price([Facts.row()], {String.t(), String.t() | nil}, String.t()) :: pos_integer() | nil
  def price(rows, {seller, buyer}, item) do
    case Facts.price(rows, seller, item) do
      nil -> nil
      base -> World.price_for_trust(base, trust(rows, seller, buyer))
    end
  end

  @spec offer_copper([Facts.row()], String.t(), map()) :: integer() | nil
  def offer_copper(rows, listener, offer) do
    quantity = Map.get(offer, "quantity", 1)

    case price(rows, {offer["seller"], listener}, offer["item"]) do
      nil -> offer["copper"]
      unit -> unit * quantity
    end
  end

  @spec items_for_sale([Facts.row()], String.t(), String.t() | nil) :: [
          %{item: String.t(), copper: pos_integer()}
        ]
  def items_for_sale(rows, seller, buyer) do
    score = trust(rows, seller, buyer)

    for %{item: name, copper: base} <- Facts.items_for_sale(rows, seller),
        do: %{item: name, copper: World.price_for_trust(base, score)}
  end

  @spec trust([Facts.row()], String.t(), String.t() | nil) :: float()
  def trust(rows, seller, buyer) when is_binary(seller) and is_binary(buyer) do
    if uuid?(seller) and uuid?(buyer) do
      Characters.relationship_score(seller, buyer)
    else
      rows |> Skills.sheet(buyer) |> get_in(["stats", "CHA"]) |> Characters.starting_trust()
    end
  end

  def trust(_rows, _seller, _buyer), do: 0.0

  defp uuid?(value), do: match?({:ok, _}, Ecto.UUID.cast(value))
end
