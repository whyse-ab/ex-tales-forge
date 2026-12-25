defmodule TalesForge.Game.Chronicle.Say.Trade do
  @moduledoc """
  The facts of a price question in a `/say` (#989, decision 0053), as the GM
  narrates them: the offer that the engine opened, or the seller's inventory and
  prices (`TalesForge.Game.Chronicle.Commands.PriceQuestion`). `heard` is the
  text that the seller's GM context adds after the words. The narration
  guard keeps the narration to these facts.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Commands.PriceQuestion
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Pricing
  alias TalesForge.World

  @typedoc """
  The reply of the seller `seller` (its name): the open `offer` (item name
  and copper), or no offer and the `inventory` with prices.
  """
  @type t :: %{
          seller: String.t(),
          offer: %{item: String.t(), copper: integer()} | nil,
          items: [%{item: String.t(), copper: integer()}],
          heard: String.t()
        }

  @doc "The facts of the `said` fact `said` on `rows`, or nil when its words are no price question."
  @spec of([Chronicle.row()], map()) :: t() | nil
  def of(rows, %{"speaker" => speaker, "listener" => listener, "words" => words}) do
    case PriceQuestion.reply(rows, listener, words) do
      {:offer, _item} ->
        offered(rows, Offers.open(rows, speaker), listener)

      :inventory ->
        inventory(Facts.name(rows, listener), Pricing.items_for_sale(rows, listener, speaker))

      _no_price_question ->
        nil
    end
  end

  defp offered(rows, %{seller: listener, item: item, copper: copper}, listener) do
    item = Facts.name(rows, item)

    %{
      seller: Facts.name(rows, listener),
      offer: %{item: item, copper: copper},
      items: [],
      heard:
        " You offered the character #{item} for #{World.money(copper)}. The offer is open. " <>
          "Say this price and no other. The character pays and gets the goods only " <>
          "after accepting."
    }
  end

  defp offered(_rows, _no_offer, _listener), do: nil

  defp inventory(seller, inventory) do
    %{
      seller: seller,
      offer: nil,
      items: inventory,
      heard:
        " You sell these goods at these prices: #{list(inventory)}. Tell them in character, " <>
          "with these prices only. No offer is open yet: the character names an item first."
    }
  end

  @doc "The inventory and prices as a line says them: \"ale for 2 copper and bowl of stew for 5 copper\"."
  @spec list([%{item: String.t(), copper: integer()}]) :: String.t()
  def list(inventory) do
    said = Enum.map(inventory, &"#{String.downcase(&1.item)} for #{World.money(&1.copper)}")

    case Enum.split(said, -1) do
      {[], last} -> Enum.join(last)
      {first, [last]} -> Enum.join(first, ", ") <> " and " <> last
    end
  end
end
