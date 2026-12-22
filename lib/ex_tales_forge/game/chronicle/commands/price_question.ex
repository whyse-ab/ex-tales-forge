defmodule TalesForge.Game.Chronicle.Commands.PriceQuestion do
  @moduledoc """
  A price question in a `/say` (#989, decision 0053). Pure: Elixir reads the
  words, and no LLM decides the reply.

  Coins handed over with no question ("Here's a silver") are a payment or a
  gift, also when the listener sells nothing. A question never books coins.

  When the listener sells items (it has inventory, as `Cast.seller/2` reads it)
  and the words are a question:

    * a question that names one item of the listener's inventory is `{:offer, item}`:
      the engine opens the listener's offer of one item, at the stock price
      (`Facts.price/3`), to the speaker. Nothing moves.
    * a question about trade that names no item, or names more than one, is
      `:inventory`: the listener tells its inventory and prices (`Facts.items_for_sale/2`).
      No offer opens.

  Trade words that are no question stay grounded too (#1138, #983,
  `Commands.TradeWords`):

    * "Show me the short sword" is `{:offer, item}`, as a question.
    * "I'll take the short sword" is `{:buy, item}`: the engine settles the
      open offer of that item, or sells it at the stock price.
    * "Here's six silver for it" is `{:pay, copper}`: the coins settle the
      open offer of the listener, or go to the listener as a gift.

  `Commands.TradeBooking` books the reply. Other words ("Hello", "Is the
  road safe?") give nil.
  """

  alias TalesForge.Game.Chronicle.Commands.TradeBooking
  alias TalesForge.Game.Chronicle.Commands.TradeWords
  alias TalesForge.Game.Chronicle.Facts

  @question_words ~w(what whats how any anything do does have got is are can could
                     may will would which where who)

  @trade ~r/\b(?:cost|costs|price|prices|priced|how\s+much|sell|sells|selling|buy|ware(?:s)|goods|for\s+sale|menu)\b/u

  @typedoc "The reply to a price question."
  @type reply :: TradeBooking.reply()

  @doc "The reply of `listener` to the `words` of a `/say`, on `rows`. Words to the room with no listener get nil."
  @spec reply([Facts.row()], String.t() | nil, String.t()) :: reply()
  def reply(_rows, nil, _words), do: nil

  def reply(rows, listener, words) do
    text = TradeWords.normalize(words)
    inventory = item_ids(rows, listener)

    cond do
      question?(words, text) and inventory == [] -> nil
      question?(words, text) -> named(rows, items(rows, inventory, text), text)
      copper = TradeWords.paid(text) -> {:pay, copper}
      inventory == [] -> nil
      true -> intended(TradeWords.intent(text), items(rows, inventory, text))
    end
  end

  # The items of `inventory` that `text` names.
  defp items(rows, inventory, text),
    do: Enum.filter(inventory, &TradeWords.names?(text, Facts.name(rows, &1)))

  # One named item that the words show or take.
  defp intended(:show, [item]), do: {:offer, item}
  defp intended(:buy, [item]), do: {:buy, item}
  defp intended(_intent, _items), do: nil

  # One named item is its offer. More than one, or a trade question that
  # names none, is the inventory list.
  defp named(_rows, [item], _text), do: {:offer, item}
  defp named(rows, [], text), do: if(trade?(rows, text), do: :inventory)
  defp named(_rows, _many, _text), do: :inventory

  @doc """
  The rows that the `said` fact `said` adds after it, and the words that the
  reply adds (`Commands.TradeBooking`): the listener's offer, a buy, a
  payment or a gift of coins, else none.
  """
  @spec book([Facts.row()], map()) :: {[map()], String.t()}
  def book(rows, %{"speaker" => speaker, "listener" => listener, "words" => words}),
    do: TradeBooking.book(rows, {speaker, listener}, reply(rows, listener, words))

  @doc """
  The open `offer` fact of `seller` to `to` for one `item`, at the stock
  price, or nil when the seller has no price for it.
  """
  @spec offer([Facts.row()], {String.t(), String.t()}, String.t()) :: map() | nil
  def offer(rows, {seller, to}, item) do
    if copper = Facts.price(rows, seller, item) do
      %{
        "fact" => "offer",
        "seller" => seller,
        "to" => to,
        "item" => item,
        "quantity" => 1,
        "copper" => copper
      }
    end
  end

  # The items `seller` has in stock and has a price for.
  defp item_ids(rows, seller) do
    for %{id: id} <- Facts.stock(rows, seller), Facts.price(rows, seller, id), do: id
  end

  defp question?(words, text) do
    String.ends_with?(String.trim(words), "?") or
      List.first(String.split(text)) in @question_words
  end

  # A question about trade: a trade word, or the name of any item.
  defp trade?(rows, text),
    do:
      Regex.match?(@trade, text) or
        Enum.any?(Facts.items(rows), &TradeWords.names?(text, Facts.name(rows, &1)))
end
