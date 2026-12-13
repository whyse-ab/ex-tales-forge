defmodule TalesForge.Turn.Trade.Bundle do
  @moduledoc """
  Several items in one buy: "the stew and the bread" is one offer of both
  (`"items"`), and "stew or bread" is the pick-one `"options"`
  (`TalesForge.Turn.Trade.Offer`).

  The game finds the items only by the names (or last name words) of the stock
  of one present trader in the player's words, outside quotes (quoted words
  when those name none, `TalesForge.Turn.Intent.QuotedOrder`), and logs each
  match. A last word that two items share names none of them. Once one item is
  named, any other word of a name that only one item has names that item too.
  Two matches or more make a bundle; one match is the single-item buy.
  """

  require Logger

  alias TalesForge.Turn.Intent.QuotedOrder
  alias TalesForge.Turn.Structs.SingleAction

  @own ~w(item_id price_copper quantity options)
  @filler ~w(of and the a an with or)

  @doc """
  True when the words only ask: a price, not a purchase. A sentence that names
  an item of `stock` must be a question ("how about the stew and the bread?
  I smile." asks); with none named, every sentence must be one.

      iex> alias TalesForge.Turn.Trade.Bundle
      iex> Bundle.asked?("I buy the stew. Is it hot?", [%{"id" => "stew", "name" => "Stew"}])
      false
      iex> Bundle.asked?("How about the stew? I smile.", [%{"id" => "stew", "name" => "Stew"}])
      true
  """
  @spec asked?(String.t() | nil, [map()]) :: boolean()
  def asked?(text, stock \\ [])

  def asked?(text, stock) when is_binary(text) do
    sentences = sentences(text)
    read = QuotedOrder.reader(text, &(items_named(&1, stock) != []))
    whole = text |> read.() |> items_named(stock)
    named = Enum.filter(sentences, &names_one?(read.(&1), whole, stock))
    asking = if named == [], do: sentences, else: named
    asking != [] and Enum.all?(asking, &String.ends_with?(&1, "?"))
  end

  def asked?(_text, _stock), do: false

  @doc """
  The buy `action` with the items its words `text` name, or nil when they
  name no two items of one trader's list (`listed/2`; nil also when the
  action has its `"items"` already: an accepted offer is left alone). A
  sold-out item is named too, so Inventory counters the bundle.
  """
  @spec named(SingleAction.t(), %{String.t() => struct()}, String.t() | nil) ::
          SingleAction.t() | nil
  def named(%SingleAction{parameters: %{"items" => _}}, _traders, _text), do: nil

  def named(%SingleAction{} = action, traders, text) do
    stocks = Map.new(traders, fn {id, trader} -> {id, listed(trader)} end)
    words = QuotedOrder.words(text, &names_any?(&1, stocks))

    case sellers(stocks, seller(action), words) do
      [{npc_id, ids}] ->
        ids = bought(words, ids, stocks[npc_id])
        Logger.info("buy names #{Enum.join(ids, ", ")} of #{npc_id} in #{inspect(text)}")
        %{action | parameters: choose(action.parameters || %{}, {npc_id, ids}, words)}

      _ ->
        nil
    end
  end

  @doc """
  What the traders (`TalesForge.Characters.GameCharacter`) list for sale: the stock of
  `npc_id`, or of all when it names none. A trader lists what its pack lists
  (`runtime["catalogue"]`) and what it has: an item sold out is gone from its
  inventory (`TalesForge.Items.Goods.remove_item/3`), not at 0.
  """
  @spec listed(%{String.t() => struct()}, String.t()) :: [map()]
  def listed(traders, npc_id) do
    case Map.fetch(traders, npc_id) do
      {:ok, trader} -> listed(trader)
      :error -> traders |> Map.values() |> Enum.flat_map(&listed/1)
    end
  end

  defp listed(%{runtime: runtime, inventory: inventory}),
    do: Enum.uniq_by(Map.get(runtime, "catalogue", []) ++ inventory, & &1["id"])

  @doc "The id of the first item of `stock` the words `text` (quotes already left out) name, or nil."
  @spec single(String.t() | nil, [map()]) :: String.t() | nil
  def single(text, stock), do: text |> items_named(stock) |> Enum.find_value(& &1["id"])

  @doc """
  The offer fields (`:item`, `:price`, `:items`) for the items of `ids` that
  `stock` has, or `:error` when it has none. An id the stock lacks (sold out)
  is left out: the caller counters with what is there.
  """
  @spec offer_fields([map()], [String.t()]) :: {:ok, keyword()} | :error
  def offer_fields(stock, ids) do
    legs =
      for id <- ids,
          item <- stock,
          item["id"] == id,
          do: %{"item" => goods(item), "price" => item["price_copper"] || 0}

    case legs do
      [] -> :error
      [%{"item" => item, "price" => price}] -> {:ok, item: item, price: price}
      _ -> {:ok, price: legs |> Enum.map(& &1["price"]) |> Enum.sum(), items: legs}
    end
  end

  @doc "What the seller `giver` says of the bundle `items` for `price`."
  @spec text(String.t(), [map()], non_neg_integer()) :: String.t()
  def text(giver, items, price) do
    sold = Enum.map_join(items, ", and ", &"#{&1["item"]["name"]} for #{&1["price"]}c")
    "#{giver} sells #{sold}, #{price}c in all"
  end

  @doc "The buy that accepts the stored offer of `items` (`offer_fields/2`): each at its stock price."
  @spec accepting(map()) :: SingleAction.t()
  def accepting(%{"giver" => giver, "items" => items}) do
    ids = Enum.map(items, & &1["item"]["id"])
    %SingleAction{action_type: :buy, target: giver, parameters: %{"items" => ids}}
  end

  @doc """
  The transaction `t` after the buy of each of `ids` at its stock price, by
  `decide` (one item, `{:ok, t}` or `{:error, reason}`): all of them or, when
  one fails, that error and nothing else. The trader counters, with the
  `offer` of what it has and nothing moved, when the player names (`named`)
  less than the sum or an item is sold out. A named price above the sum is
  paid in full: the surplus goes with the first item.
  """
  @spec settle(map(), map(), {[String.t()], integer() | nil, (map() -> term())}) :: term()
  def settle(t, %{price: total, items: legs} = offer, {ids, named, decide}) do
    paid = named || total

    if paid < total or length(legs) < length(ids),
      do: {:ok, offer},
      else: buy_each(t, {ids, paid - total}, decide)
  end

  defp buy_each(%{action: action} = t, {ids, surplus}, decide) do
    bought =
      Enum.reduce_while(ids, {:ok, %{t | applied: []}}, fn id, {:ok, so_far} ->
        extra = if so_far.applied == [], do: surplus, else: 0

        case decide.(%{so_far | action: leg(action, id, extra)}) do
          {:ok, done} ->
            {:cont, {:ok, %{done | action: action, applied: so_far.applied ++ done.applied}}}

          failed ->
            {:halt, failed}
        end
      end)

    with {:ok, done} <- bought, do: {:ok, %{done | applied: [Enum.join(done.applied, "; ")]}}
  end

  defp leg(%{parameters: params} = action, id, surcharge) do
    leg =
      params
      |> Map.drop(~w(items named_price))
      |> Map.merge(%{"item_id" => id, "surcharge" => surcharge})

    %{action | parameters: leg}
  end

  defp goods(item), do: %{"id" => item["id"], "name" => item["name"], "quantity" => 1}

  defp seller(%SingleAction{target: target, parameters: params}),
    do: to_string(Map.get(params || %{}, "npc_id") || target)

  defp names_any?(words, stocks),
    do: Enum.any?(stocks, fn {_id, stock} -> items_named(words, stock) != [] end)

  # The traders with two items or more named: the named seller's, else all.
  defp sellers(stocks, named, words) do
    stocks = if Map.has_key?(stocks, named), do: Map.take(stocks, [named]), else: stocks

    for {id, stock} <- stocks,
        [_, _ | _] = items <- [items_named(words, stock)],
        do: {id, Enum.map(items, & &1["id"])}
  end

  # Of the `ids` the line names, the ones its statements name when it also
  # asks about others: "How about the stew? I buy the bread." buys the bread.
  defp bought(text, ids, stock) do
    statements = text |> sentences() |> Enum.reject(&String.ends_with?(&1, "?"))

    case for id <- ids,
             item = Enum.find(stock, &(&1["id"] == id)),
             named_by?(statements, item, stock),
             do: id do
      [] -> ids
      named -> named
    end
  end

  defp named_by?(sentences, item, stock),
    do: Enum.any?(sentences, &names_one?(&1, [item], stock))

  # One item is the plain buy of it; "stew or bread" offers a pick of them,
  # anything else all of them.
  defp choose(params, {npc_id, [id]}, _text),
    do: params |> Map.drop(@own) |> Map.merge(%{"npc_id" => npc_id, "item_id" => id})

  defp choose(params, {npc_id, ids}, words) do
    either? = Regex.match?(~r/\bor\b/, String.downcase(words))
    key = if either?, do: "options", else: "items"
    params |> Map.drop(@own) |> Map.merge(%{"npc_id" => npc_id, key => ids})
  end

  # An item is named by its whole name ("bread and cheese") or by the last
  # word of its name ("stew", "cheese") when no other item of the stock ends
  # in it: "a loaf of bread" is no item of a stock that has Bread and Cheese.
  # Once one item is named so, another word of a name ("bread") that only one
  # item has names that item too, so "the stew and the bread" is both.
  defp items_named(text, stock) do
    words = split(text)

    if Enum.any?(stock, &named_in?(words, &1, stock)),
      do: Enum.filter(stock, &named?(words, &1, stock)),
      else: []
  end

  # One of `items`, from a line that named them, is in the sentence `text`.
  defp names_one?(text, items, stock) do
    words = split(text)
    Enum.any?(items, &named?(words, &1, stock))
  end

  defp named?(words, item, stock),
    do: named_in?(words, item, stock) or word_named?(words, item, stock)

  defp named_in?(words, item, stock) do
    spoken = " #{Enum.join(words, " ")} "
    ends = Enum.frequencies_by(stock, &last_word/1)

    String.contains?(spoken, " #{item["name"] |> split() |> Enum.join(" ")} ") or
      (String.contains?(spoken, " #{last_word(item)} ") and ends[last_word(item)] == 1)
  end

  defp word_named?(words, item, stock) do
    owners = stock |> Enum.flat_map(&name_words/1) |> Enum.frequencies()
    Enum.any?(name_words(item), &(&1 in words and owners[&1] == 1))
  end

  defp name_words(item),
    do:
      item["name"]
      |> split()
      |> Enum.reject(&(&1 in @filler or String.length(&1) < 3))
      |> Enum.uniq()

  defp last_word(item), do: item["name"] |> split() |> List.last()

  defp sentences(text), do: Regex.split(~r/(?<=[.!?;])\s+/, String.trim(text), trim: true)

  defp split(text),
    do: ~r/[a-z]+/ |> Regex.scan(String.downcase(to_string(text))) |> List.flatten()
end

defmodule TalesForge.Turn.Trade.Bargain do
  @moduledoc """
  Bargaining (catalogue v2, `JEV_CATALOGUE_V2`; decision 2026-10-12
  "catalogue v2 rules", item 6, numbers approved):

    * Haggling is a persuasion roll.
    * Appraisal is a separate, optional roll. A success tells the true value
      and the fair local price. Knowing the price gives +2 to persuasion
      (+3 at appraisal 10 or higher), and the haggle then starts from the
      fair price.
    * A success moves the price 10 to 20 % (10 % plus 1 % for each point
      the roll is under the skill, at most 20 %). A partial success moves
      it 10 %.
    * A failure keeps the asking price. No haggle goes past the fair price
      minus 10 % (for a sale: plus 10 %).

  **PROVISIONAL:** the fair local price is the asking price without the
  trader's markup of 10 % (`@markup_percent`). The world has no separate
  fair price yet.

  All functions are pure apart from the dice (`:rolls` injects them).
  """

  alias TalesForge.Turn.Rules.Mechanics

  @markup_percent 10
  @cap_percent 10

  @haggle ~r/\b(haggl\w*|barter\w*|bargain\w*|lower (?:the|your|his|her) price|better price|cheaper|discount|knock \w+ off|talk (?:him|her|them) down)\b/i
  @appraise ~r/\b(apprais\w*|assess (?:its|the) (?:worth|value)|judge (?:its|the) (?:worth|value)|what (?:is|it's) (?:it )?(?:really )?worth)\b/i

  defmodule Deal do
    @moduledoc """
    What a haggle is over: a `:buy` or a `:sell` at `price` (the asking price
    for a buy, the offer for a sale). `fair` is set by
    `TalesForge.Turn.Trade.Bargain.haggle/3`.
    """
    defstruct [:kind, :price, :fair]

    @typedoc "A buy or a sale at a price."
    @type t :: %__MODULE__{
            kind: :buy | :sell,
            price: non_neg_integer(),
            fair: non_neg_integer() | nil
          }
  end

  @typedoc "The result of a haggle."
  @type result :: %{
          required(String.t()) => term()
        }

  @doc """
  True when the player's words ask for a haggle.

      iex> TalesForge.Turn.Trade.Bargain.haggle?("I buy the rope, but I haggle hard")
      true
      iex> TalesForge.Turn.Trade.Bargain.haggle?("I buy the rope")
      false
  """
  @spec haggle?(String.t()) :: boolean()
  def haggle?(text) when is_binary(text), do: Regex.match?(@haggle, text)
  def haggle?(_text), do: false

  @doc "True when the player's words ask for an appraisal."
  @spec appraise?(String.t()) :: boolean()
  def appraise?(text) when is_binary(text), do: Regex.match?(@appraise, text)
  def appraise?(_text), do: false

  @doc """
  The fair local price for an asking price (PROVISIONAL: the asking price
  without a 10 % markup; for a sale, the offer plus 10 %).

      iex> TalesForge.Turn.Trade.Bargain.fair_price(:buy, 110)
      100
      iex> TalesForge.Turn.Trade.Bargain.fair_price(:sell, 100)
      110
  """
  @spec fair_price(:buy | :sell, non_neg_integer()) :: non_neg_integer()
  def fair_price(:buy, asking), do: round(asking * 100 / (100 + @markup_percent))
  def fair_price(:sell, offer), do: round(offer * (100 + @markup_percent) / 100)

  @doc """
  Plays a haggle over the deal's `price` (the asking price for a buy, the
  offer for a sale). Rolls appraisal first when `appraise` is true. Returns the
  character (with the learning points of the rolls) and the result:
  `"price_copper"`, `"fair_copper"`, `"appraised"`, `"outcome"` and
  `"rolls"`.

  `opts`: `:appraise` (default false), `:rolls` (`%{"appraisal" => n,
  "persuasion" => n}`, for tests).

      iex> char = %{"skills" => %{"persuasion" => 25}, "stats" => %{"CHA" => 10}}
      iex> {_char, r} = TalesForge.Turn.Trade.Bargain.haggle(char, %TalesForge.Turn.Trade.Bargain.Deal{kind: :buy, price: 110}, rolls: %{"persuasion" => 10})
      iex> {r["outcome"], r["price_copper"]}
      {"success", 96}
      iex> {_char, r} = TalesForge.Turn.Trade.Bargain.haggle(char, %TalesForge.Turn.Trade.Bargain.Deal{kind: :buy, price: 110}, rolls: %{"persuasion" => 60})
      iex> {r["outcome"], r["price_copper"]}
      {"failure", 110}
  """
  @spec haggle(map(), Deal.t(), keyword()) :: {map(), result()}
  def haggle(character, %Deal{kind: kind, price: price} = deal, opts \\ []) do
    rolls = Keyword.get(opts, :rolls, %{})
    fair = fair_price(kind, price)

    {appraised, appraisal} = appraise(character, rolls, Keyword.get(opts, :appraise, false))
    known? = known_price?(appraisal)

    start = if known?, do: fair, else: price
    bonus = if known?, do: knowledge_bonus(appraised), else: 0

    {haggled, persuasion} =
      Mechanics.perform_and_apply(appraised, "persuasion",
        roll: rolls["persuasion"],
        modifier: bonus
      )

    deal = %{deal | fair: fair}
    {haggled, result(deal, move(deal, start, percent(persuasion)), {appraisal, persuasion})}
  end

  defp result(%Deal{} = deal, moved, {appraisal, persuasion}) do
    %{
      "price_copper" => moved,
      "asking_copper" => deal.price,
      "fair_copper" => deal.fair,
      "appraised" => known_price?(appraisal),
      "outcome" => persuasion.outcome,
      "rolls" => Enum.reject([appraisal, persuasion], &is_nil/1) |> Enum.map(&roll_map/1)
    }
  end

  defp appraise(character, rolls, true),
    do: Mechanics.perform_and_apply(character, "appraisal", roll: rolls["appraisal"], modifier: 0)

  defp appraise(character, _rolls, false), do: {character, nil}

  defp known_price?(nil), do: false

  defp known_price?(appraisal),
    do: appraisal.outcome in ["critical_success", "success", "partial_success"]

  # +10 to persuasion for a known price, +15 at appraisal 50 or higher.
  defp knowledge_bonus(character) do
    if (get_in(character, ["skills", "appraisal"]) || 0) >= 50, do: 15, else: 10
  end

  # 10 % plus 1 % for each 5 points under the skill, at most 20 %; a critical
  # success moves the full 20 % (better than expected); a partial success
  # moves 10 %; a failure moves nothing.
  defp percent(%{outcome: "critical_success"}), do: 20

  defp percent(%{outcome: "success", roll: roll, effective_skill: skill}),
    do: min(20, 10 + div(max(0, skill - roll), 5))

  defp percent(%{outcome: "partial_success"}), do: 10
  defp percent(_resolution), do: 0

  # A failure keeps the asking price. The cap: never past fair -10 % (+10 %
  # for a sale).
  defp move(%Deal{price: price}, _start, 0), do: price

  defp move(%Deal{kind: :buy, fair: fair, price: price}, start, percent) do
    floor = round(fair * (100 - @cap_percent) / 100)
    start |> Kernel.*(100 - percent) |> Kernel./(100) |> round() |> max(floor) |> min(price)
  end

  defp move(%Deal{kind: :sell, fair: fair, price: price}, start, percent) do
    ceiling = round(fair * (100 + @cap_percent) / 100)
    start |> Kernel.*(100 + percent) |> Kernel./(100) |> round() |> min(ceiling) |> max(price)
  end

  defp roll_map(resolution),
    do: %{
      "skill" => resolution.skill,
      "roll" => resolution.roll,
      "outcome" => resolution.outcome
    }
end
