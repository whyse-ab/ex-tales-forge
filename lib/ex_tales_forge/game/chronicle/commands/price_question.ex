defmodule TalesForge.Game.Chronicle.Commands.PriceQuestion do
  @moduledoc """
  A price question in a `/say` (#989, decision 0053). Pure: Elixir reads the
  words, and no LLM decides the reply.

  When the listener sells goods (it has inventory, as `Cast.seller/2` reads it)
  and the words are a question:

    * a question that names one item of the listener's inventory is `{:offer, item}`:
      the engine opens the listener's offer of one item, at the stock price
      (`Facts.price/3`), to the speaker. Nothing moves.
    * a question about trade that names no ware, or names more than one, is
      `:inventory`: the listener tells its inventory and prices (`Facts.items_for_sale/2`).
      No offer opens.

  Other words ("Hello", "Is the road safe?") give nil.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.World

  @question_words ~w(what whats how any anything do does have got is are can could
                     may will would which where who)

  @trade ~r/\b(?:cost|costs|price|prices|priced|how\s+much|sell|sells|selling|buy|ware(?:s)|goods|for\s+sale|menu)\b/u

  # Words of an item name that do not name the item ("Bowl of Stew" is stew).
  @generic ~w(a an the of and bowl mug cup flask bottle coil quiver piece plate)

  @typedoc "The reply to a price question."
  @type reply :: {:offer, String.t()} | :inventory | nil

  @doc "The reply of `listener` to the `words` of a `/say`, on `rows`. Words to the room with no listener get nil."
  @spec reply([Facts.row()], String.t() | nil, String.t()) :: reply()
  def reply(_rows, nil, _words), do: nil

  def reply(rows, listener, words) do
    text = normalize(words)
    inventory = item_ids(rows, listener)

    if inventory != [] and question?(words, text), do: named(rows, inventory, text)
  end

  # One named ware is its offer. More than one, or a trade question that
  # names none, is the inventory list.
  defp named(rows, inventory, text) do
    case Enum.filter(inventory, &names?(text, Facts.name(rows, &1))) do
      [item] -> {:offer, item}
      [] -> if trade?(rows, text), do: :inventory
      _many -> :inventory
    end
  end

  @doc """
  The rows that the `said` fact `said` adds after it, and the words that the
  reply adds: the listener's offer when the words ask the price of one of
  its inventory, else none.
  """
  @spec book([Facts.row()], map()) :: {[map()], String.t()}
  def book(rows, %{"speaker" => speaker, "listener" => listener, "words" => words}) do
    with {:offer, item} <- reply(rows, listener, words),
         %{} = offer <- offer(rows, {listener, speaker}, item) do
      {[offer],
       " #{Facts.name(rows, listener)} offers the #{Facts.name(rows, item)} for #{World.money(offer["copper"])}."}
    else
      _no_offer -> {[], ""}
    end
  end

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
        Enum.any?(Facts.items(rows), &names?(text, Facts.name(rows, &1)))

  # True when `text` names the item `name`: its whole name, or one of its
  # own words ("bread" names "Bread and Cheese"), also with a plural "s".
  defp names?(text, name) do
    name = normalize(name)
    own = String.split(name) -- @generic

    [name | own]
    |> Enum.reject(&(&1 == ""))
    |> Enum.any?(fn word ->
      Regex.match?(~r/\b#{Regex.escape(word)}s?\b/u, text)
    end)
  end

  defp normalize(text) do
    text
    |> String.downcase()
    |> String.replace(["’", "'"], "")
    |> String.split(~r/[^\p{L}\p{N}]+/u, trim: true)
    |> Enum.join(" ")
  end
end
