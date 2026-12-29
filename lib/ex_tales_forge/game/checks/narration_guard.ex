defmodule TalesForge.Game.Checks.NarrationGuard do
  @moduledoc """
  The fail-closed narration check (#833). On a clarify turn, or on a turn
  where the server booked no trade, the finished GM narration may not:

    * give a coin amount as the player's own balance when it is not the
      balance on the sheet ("I'll have your eight silver and ninety-seven
      copper back"), or tell a booked payment ("three copper total", "the
      coins you slide across"). NPC prices and offers are not amounts of
      the player. A correct balance, also in the words format of
      `TalesForge.Game.Checks.SelfCheck.Words` ("2 gold, 10 silver, no
      copper"), passes;
    * offer or serve goods that are neither in the stock of the present
      traders nor in the turn's trade outcome ("bread and cheese instead");
    * on a price question to a seller (`:trade`, #989), break its facts
      (`TalesForge.Game.Checks.NarrationGuard.Trade`). A price question
      always applies, and its replacement is the offer or the inventory.

  Number words count too ("thirty copper", "ninety-seven copper").

  When the check finds a violation, the reply becomes a server-built
  in-character line from the trader: the clarify question with the priced
  candidates from real stock, said as the price line says them
  (`TalesForge.World.money/1`), or a neutral line with no amounts and no
  goods. Pure: no Repo, no file, no LLM. The caller gives the item
  catalogue in `facts`.
  """

  alias __MODULE__.Prices
  alias __MODULE__.Trade

  @typedoc """
  What the check reads: `:clarify` (the turn's clarify map or nil),
  `:record` (the outcome record or nil), `:balance` (the player's coins
  after the turn, in copper), `:stock` (the stock of the present traders),
  `:trader` (the name of the trader who speaks, or nil), `:catalogue` (the
  item catalogue, `TalesForge.Items.catalogue/0`), `:trade` (the
  facts of a price question, `TalesForge.Game.Chronicle.Say.Trade`, or nil).
  """
  @type facts :: %{
          optional(:clarify) => map() | nil,
          optional(:record) => map() | nil,
          optional(:balance) => non_neg_integer(),
          optional(:stock) => [map()],
          optional(:speaker) => String.t() | nil,
          optional(:trader) => String.t() | nil,
          optional(:catalogue) => [map()],
          optional(:trade) => map() | nil
        }

  @type finding :: %{kind: :coins | :goods | :price, detail: String.t()}

  @payment_re ~r/\b(?:total|altogether|in\s+all|counts?\s+out|counted\s+out|your\s+change|change\s+back|(?:coppers?|silvers?|gold|coins?)\s+back|back\s+to\s+you|pays?|paid|payment|hands?\s+(?:you\s+)?over|handed)\b/
  @price_re ~r/\b(?:for|costs?|priced?|each|apiece|per)\b/
  @handover_re ~r/\bcoins?\s+you\s+(?:slide|slid|hand|pass|give|count|lay|set|put|push)\b|\b(?:sweep(?:s|ing)?|scoop(?:s|ing)?|tak(?:es|ing)|pocket(?:s|ing|ed)?|collect(?:s|ing)?|accept(?:s|ing)?|tuck(?:s|ing)?|slid(?:es|ing)?|drop(?:s|ping|ped)?)\s+(?:up\s+)?(?:the|your|a|his|her)\s+(?:coins?|coppers?|silvers?|gold)\b/
  @offer_re ~r/\b(?:instead|offers?|offered|offering|serve[sd]?|serving|rather|how\s+about|what\s+about|recommend|would\s+you\s+like|care\s+for)\b/
  @priced_candidate_re ~r/^(.+?)\s+\((\d+)c\)$/

  @neutral "waits, and asks what you mean."
  @brusque "asks shortly, \"What is it you want?\""
  @narrator "The moment passes. What do you want to do?"

  @doc "Guards stated prices in a conversation line against stored offers."
  @spec guard_prices(String.t(), String.t(), [map()]) :: String.t()
  defdelegate guard_prices(line, speaker, offers), to: Prices

  @doc "True when the check applies: a clarify turn, or a turn that booked no trade."
  @spec applies?(map() | nil, map() | nil) :: boolean()
  def applies?(clarify, _record) when is_map(clarify), do: true
  def applies?(_clarify, nil), do: false

  def applies?(_clarify, record) do
    delta = get_in(record, ["coins", "delta_copper"]) || 0
    gained = record |> get_in(["items", "gained"]) |> List.wrap()
    lost = record |> get_in(["items", "lost"]) |> List.wrap()
    delta == 0 and gained == [] and lost == []
  end

  @doc """
  The findings of the check on `prose`, or `[]` when the check does not
  apply to the turn. On a turn with no clarify and no price question, the
  check applies only when a trader speaks (#1170). A character who is not a
  trader always gets the reply, also when it tells of a tip paid before.
  """
  @spec check(String.t() | nil, facts()) :: [finding()]
  def check(prose, facts) when is_binary(prose) do
    if guards?(facts) do
      text = prose |> String.downcase() |> String.replace(["’", "‘"], "'")

      coins(text, facts) ++
        goods(text, facts) ++ Trade.check(Prices.amounts(text), text, facts[:trade])
    else
      []
    end
  end

  def check(_prose, _facts), do: []

  defp guards?(%{trade: %{}}), do: true
  defp guards?(%{clarify: %{}}), do: true
  defp guards?(facts), do: facts[:trader] != nil and applies?(nil, facts[:record])

  @doc """
  The server-built line that replaces a flagged narration: the clarify
  question with the priced candidates from real stock, or a neutral line.
  """
  @spec replacement(facts()) :: String.t()
  def replacement(%{trade: %{} = trade}), do: Trade.replacement(trade)

  def replacement(facts) do
    clarify = facts[:clarify] || %{}
    who = facts[:speaker] || facts[:trader] || clarify["npc"]
    priced = priced_candidates(List.wrap(clarify["candidates"]), facts[:stock] || [])

    cond do
      is_nil(who) -> @narrator
      clarify["style"] == "brusque" -> "#{who} #{@brusque}"
      priced == [] -> "#{who} #{@neutral}"
      true -> "#{who} asks, \"#{question(priced)}\""
    end
  end

  defp question([one]), do: "Do you mean the #{one}?"

  defp question([first | rest]) do
    {last, middle} = List.pop_at(rest, -1)
    Enum.join(["The " <> first | middle], ", ") <> ", or the " <> last <> "?"
  end

  defp priced_candidates(candidates, stock) do
    for candidate <- candidates,
        [_, name, _price] <- [Regex.run(@priced_candidate_re, candidate) || []],
        item when not is_nil(item) <- [stock_item(stock, name)] do
      "#{String.downcase(name)} for " <>
        TalesForge.World.money(item["price_copper"] || 0)
    end
  end

  defp stock_item(stock, name) do
    down = String.downcase(name)
    Enum.find(stock, &(String.downcase(&1["name"] || &1["id"] || "") == down))
  end

  defp coins(text, facts) do
    balance = facts[:balance] || 0
    lists = Prices.spans(Regex.scan(Prices.list_re(), text, return: :index))
    listed(lists, text, balance) ++ singles(text, lists, balance) ++ handover(text)
  end

  defp listed(lists, text, balance) do
    for {start, stop} <- lists,
        phrase = binary_part(text, start, stop - start),
        Prices.parts_copper(phrase) != balance,
        do: %{kind: :coins, detail: phrase}
  end

  defp singles(text, lists, balance) do
    for {start, stop} <- Prices.spans(Regex.scan(Prices.coin_re(), text, return: :index)),
        not Prices.inside?(start, lists),
        phrase = binary_part(text, start, stop - start),
        wrong_amount?(Prices.sentence_at(text, start), Prices.parts_copper(phrase), balance),
        do: %{kind: :coins, detail: phrase}
  end

  defp handover(text) do
    for [phrase] <- Regex.scan(@handover_re, text), do: %{kind: :coins, detail: phrase}
  end

  defp wrong_amount?(sentence, amount, balance) do
    (Regex.match?(@payment_re, sentence) and not Regex.match?(@price_re, sentence)) or
      (Regex.match?(Prices.own_re(), sentence) and amount != balance)
  end

  defp goods(text, facts) do
    stock = facts[:stock] || []
    moved = outcome_items(facts[:record])
    allowed = stock ++ moved

    text
    |> offered_or_served()
    |> Enum.flat_map(&named_items(&1, allowed ++ (facts[:catalogue] || [])))
    |> Enum.uniq_by(& &1["id"])
    |> Enum.reject(&allowed?(&1, allowed))
    |> Enum.map(&%{kind: :goods, detail: String.downcase(&1["name"] || &1["id"])})
  end

  defp allowed?(item, allowed), do: Enum.any?(allowed, &(&1["id"] == item["id"]))

  defp offered_or_served(text) do
    offered =
      text
      |> String.split(~r/(?<=[.!?;])\s+/)
      |> Enum.filter(&Regex.match?(@offer_re, &1))

    offered ++ Enum.map(handed(text), &List.last/1)
  end

  @give_re ~r/\b(?:hands|gives|passes|slides|offers|serves)\s+(?:you\s+)?(?:(?:a|an|the|some|your)\s+)?([a-z' -]+?)(?:[.,;!?]|\s+for\b|\s+and\b|$)/
  @place_re ~r/\b(?:slides?|sets?|places?|puts?|pushes)\s+(?:(?:a|an|the|some)\s+)?([a-z' -]+?)\s+(?:(?:across|over)(?:\s+the\s+[a-z]+)?\s+to|in\s+front\s+of|before|toward|towards)\s+you\b|\bsets?\s+(?:(?:a|an|the|some)\s+)?([a-z' -]+?)\s+before\s+you\b/

  defp handed(text), do: Regex.scan(@give_re, text) ++ Regex.scan(@place_re, text)

  defp outcome_items(record) do
    items = (record || %{})["items"] || %{}
    List.wrap(items["gained"]) ++ List.wrap(items["lost"])
  end

  defp named_items(phrase, known) do
    phrase = String.downcase(phrase)

    Enum.filter(known, fn item ->
      Enum.any?(phrases(item), &Regex.match?(~r/\b#{Regex.escape(&1)}\b/, phrase))
    end)
  end

  @generic ~w(bowl mug flask bottle coil quiver piece of a the and)

  defp phrases(item) do
    name = String.downcase(item["name"] || item["id"] || "")
    words = String.split(name)
    last = List.last(words)

    short? = length(words) > 1 and Enum.at(words, -2) == "of" and last not in @generic
    if short?, do: [name, last], else: [name]
  end
end
