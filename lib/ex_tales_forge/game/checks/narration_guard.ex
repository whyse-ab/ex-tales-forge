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
    * on a price question to a seller (`:trade`, #989, decision 0053): quote
      a price that is not the open offer's (or, with no offer, not one of the
      seller's wares), tell a payment, or hand over goods. The engine opened
      the offer, and the player pays only with `/accept`.

  Number words count too ("thirty copper", "ninety-seven copper").

  When the check finds a violation, the reply becomes a server-built
  in-character line from the trader: the clarify question with the priced
  candidates from real stock, said as the price line says them
  (`TalesForge.World.money/1`), or a neutral line with no amounts and no
  goods. On a price question the line is the seller's offer or wares, from
  the facts. Pure: no Repo, no file, no LLM. The caller gives the item
  catalogue in `facts`.
  """

  @typedoc """
  What the check reads: `:clarify` (the turn's clarify map or nil),
  `:record` (the outcome record or nil), `:balance` (the player's coins
  after the turn, in copper), `:stock` (the stock of the present traders),
  `:trader` (the name of the trader who speaks, or nil), `:catalogue` (the
  item catalogue, `TalesForge.Characters.item_catalogue/0`), `:trade` (the
  reply of a seller to a price question, `t:TalesForge.Game.Chronicle.Say.trade/0`,
  or nil).
  """
  @type facts :: %{
          optional(:clarify) => map() | nil,
          optional(:record) => map() | nil,
          optional(:balance) => non_neg_integer(),
          optional(:stock) => [map()],
          optional(:trader) => String.t() | nil,
          optional(:catalogue) => [map()],
          optional(:trade) => map() | nil
        }

  @type finding :: %{kind: :coins | :goods | :price, detail: String.t()}

  @units %{
    "one" => 1,
    "two" => 2,
    "three" => 3,
    "four" => 4,
    "five" => 5,
    "six" => 6,
    "seven" => 7,
    "eight" => 8,
    "nine" => 9
  }
  @teens %{
    "ten" => 10,
    "eleven" => 11,
    "twelve" => 12,
    "thirteen" => 13,
    "fourteen" => 14,
    "fifteen" => 15,
    "sixteen" => 16,
    "seventeen" => 17,
    "eighteen" => 18,
    "nineteen" => 19
  }
  @tens %{
    "twenty" => 20,
    "thirty" => 30,
    "forty" => 40,
    "fifty" => 50,
    "sixty" => 60,
    "seventy" => 70,
    "eighty" => 80,
    "ninety" => 90
  }

  @unit_words Enum.join(Map.keys(@units), "|")
  @tens_words Enum.join(Map.keys(@tens), "|")

  @number "(?:\\d+|a|an|#{Enum.join(Map.keys(@teens), "|")}|#{@unit_words}|" <>
            "(?:#{@tens_words})(?:[- ](?:#{@unit_words}))?|hundred)"

  @coin "(?:#{@number})\\s+(?:coppers?|silvers?|gold)"
  @coin_re Regex.compile!("\\b#{@coin}\\b")
  # The words format of SelfCheck.Words: "2 gold, 10 silver, no copper".
  @list_re Regex.compile!(
             "\\b(?:#{@coin}|no\\s+(?:coppers?|silvers?|gold))" <>
               "(?:,?\\s+(?:and\\s+)?(?:#{@coin}|no\\s+(?:coppers?|silvers?|gold)))+"
           )
  @part_re Regex.compile!("\\b(#{@number}|no)\\s+(coppers?|silvers?|gold)\\b")
  @copper %{"copper" => 1, "coppers" => 1, "silver" => 10, "silvers" => 10, "gold" => 500}

  # The amount is the player's own: "your eight silver", "you have", "you still have".
  @own_re ~r/\b(?:your|you\s+(?:still\s+|now\s+)?(?:have|hold|carry|keep|got)|you've\s+got|left\s+(?:with|in\s+your))\b/

  # A booked payment or its change: "three copper total", "counts out",
  # "your change", "thirty copper back".
  @payment_re ~r/\b(?:total|altogether|in\s+all|counts?\s+out|counted\s+out|your\s+change|change\s+back|(?:coppers?|silvers?|gold|coins?)\s+back|back\s+to\s+you|pays?|paid|payment|hands?\s+(?:you\s+)?over|handed)\b/

  # An NPC price or offer is not an amount of the player.
  @price_re ~r/\b(?:for|costs?|priced?|each|apiece|per)\b/

  # Coins handed over or taken with no amount (ProseCheck's `:paid`).
  @handover_re ~r/\bcoins?\s+you\s+(?:slide|slid|hand|pass|give|count|lay|set|put|push)\b|\b(?:sweeps|scoops|takes|pockets|collects|accepts|tucks)\s+(?:up\s+)?(?:the|your)\s+(?:coins?|coppers|silvers?|gold)\b/

  # Goods offered or served.
  @offer_re ~r/\b(?:instead|offers?|offered|offering|serve[sd]?|serving|rather|how\s+about|what\s+about|recommend|would\s+you\s+like|care\s+for)\b/

  # On a price question, any told payment: the player pays only with `/accept`.
  @paid_re ~r/\b(?:pays?|paid|payment|counts?\s+out|counted\s+out|your\s+change)\b/

  @priced_candidate_re ~r/^(.+?)\s+\((\d+)c\)$/

  @neutral "waits, and asks what you mean."
  @brusque "says, \"Speak plainly.\""
  # With no trader to speak, the narrator asks.
  @narrator "The moment passes. What do you want to do?"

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
  apply to the turn. A price question (`:trade`) always applies.
  """
  @spec check(String.t() | nil, facts()) :: [finding()]
  def check(prose, facts) when is_binary(prose) do
    if facts[:trade] != nil or applies?(facts[:clarify], facts[:record]) do
      text = prose |> String.downcase() |> String.replace(["’", "‘"], "'")
      coins(text, facts) ++ goods(text, facts) ++ trade(text, facts)
    else
      []
    end
  end

  def check(_prose, _facts), do: []

  @doc """
  The server-built line that replaces a flagged narration: the clarify
  question with the priced candidates from real stock, or a neutral line.
  """
  @spec replacement(facts()) :: String.t()
  def replacement(%{trade: %{} = trade}), do: trade_line(trade)

  def replacement(facts) do
    clarify = facts[:clarify] || %{}
    who = facts[:trader] || clarify["npc"]
    priced = priced_candidates(List.wrap(clarify["candidates"]), facts[:stock] || [])

    cond do
      is_nil(who) -> @narrator
      clarify["style"] == "brusque" -> "#{who} #{@brusque}"
      priced == [] -> "#{who} #{@neutral}"
      true -> "#{who} asks, \"#{question(priced)}\""
    end
  end

  defp trade_line(%{seller: who, offer: %{item: item, copper: copper}}),
    do: "#{who} says, \"#{String.capitalize(item)}, #{TalesForge.World.money(copper)}.\""

  defp trade_line(%{seller: who, wares: [_ | _] = wares}),
    do: "#{who} says, \"I have #{wares(wares)}.\""

  defp trade_line(%{seller: who}), do: "#{who} #{@neutral}"

  defp wares(wares) do
    said =
      Enum.map(wares, &"#{String.downcase(&1.item)} for #{TalesForge.World.money(&1.copper)}")

    case Enum.split(said, -1) do
      {[], [one]} -> one
      {first, [last]} -> Enum.join(first, ", ") <> " and " <> last
    end
  end

  defp question([one]), do: "Do you mean the #{one}?"

  defp question([first | rest]) do
    {last, middle} = List.pop_at(rest, -1)
    Enum.join(["The " <> first | middle], ", ") <> ", or the " <> last <> "?"
  end

  # The candidates that name an item of `stock`, with the stock price said
  # as the price line says it ("Ale for 2 copper").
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

  # --- coins -------------------------------------------------------------------

  defp coins(text, facts) do
    balance = facts[:balance] || 0
    lists = spans(Regex.scan(@list_re, text, return: :index))
    listed(lists, text, balance) ++ singles(text, lists, balance) ++ handover(text)
  end

  defp spans(matches), do: Enum.map(matches, fn [{start, len} | _] -> {start, start + len} end)

  defp listed(lists, text, balance) do
    for {start, stop} <- lists,
        phrase = binary_part(text, start, stop - start),
        parts_copper(phrase) != balance,
        do: %{kind: :coins, detail: phrase}
  end

  defp singles(text, lists, balance) do
    for {start, stop} <- spans(Regex.scan(@coin_re, text, return: :index)),
        not inside?(start, lists),
        phrase = binary_part(text, start, stop - start),
        wrong_amount?(sentence_at(text, start), parts_copper(phrase), balance),
        do: %{kind: :coins, detail: phrase}
  end

  defp inside?(position, lists),
    do: Enum.any?(lists, fn {start, stop} -> position >= start and position < stop end)

  defp handover(text) do
    for [phrase] <- Regex.scan(@handover_re, text), do: %{kind: :coins, detail: phrase}
  end

  # A payment told on a turn that booked none, or the player's own balance
  # told wrong. A price or an offer of an NPC counts for neither.
  defp wrong_amount?(sentence, amount, balance) do
    own? = Regex.match?(@own_re, sentence)
    payment? = Regex.match?(@payment_re, sentence)
    price? = Regex.match?(@price_re, sentence)

    cond do
      payment? and not price? -> true
      own? -> amount != balance
      true -> false
    end
  end

  defp sentence_at(text, position) do
    before = binary_part(text, 0, position)
    rest = binary_part(text, position, byte_size(text) - position)
    start = before |> String.split(~r/(?<=[.!?;])\s+/) |> List.last() |> byte_size()
    tail = rest |> String.split(~r/(?<=[.!?;])\s+/) |> hd()
    binary_part(before, byte_size(before) - start, start) <> tail
  end

  defp parts_copper(phrase) do
    @part_re
    |> Regex.scan(phrase)
    |> Enum.map(fn [_, n, denom] -> number(n) * @copper[denom] end)
    |> Enum.sum()
  end

  defp number(word) do
    cond do
      word =~ ~r/^\d+$/ -> String.to_integer(word)
      word == "no" -> 0
      word in ["a", "an", "one"] -> 1
      word == "hundred" -> 100
      Map.has_key?(@units, word) -> @units[word]
      Map.has_key?(@teens, word) -> @teens[word]
      Map.has_key?(@tens, word) -> @tens[word]
      true -> compound(word)
    end
  end

  defp compound(word) do
    case String.split(word, ~r/[-\s]/) do
      [tens, unit] -> Map.get(@tens, tens, 0) + Map.get(@units, unit, 0)
      _ -> 0
    end
  end

  # --- trade -------------------------------------------------------------------

  # A price question (#989): only the facts' prices, no payment, no goods handed over.
  defp trade(text, %{trade: %{} = trade} = facts) do
    allowed = allowed_prices(trade)
    lists = spans(Regex.scan(@list_re, text, return: :index))
    singles = spans(Regex.scan(@coin_re, text, return: :index))
    amounts = lists ++ Enum.reject(singles, fn {start, _stop} -> inside?(start, lists) end)

    prices =
      for {start, stop} <- amounts,
          phrase = binary_part(text, start, stop - start),
          not Regex.match?(@own_re, sentence_at(text, start)),
          parts_copper(phrase) not in allowed,
          do: %{kind: :price, detail: phrase}

    paid = for [phrase] <- Regex.scan(@paid_re, text), do: %{kind: :coins, detail: phrase}
    known = (facts[:stock] || []) ++ (facts[:catalogue] || [])

    handed =
      for [_ | names] <- handed(text),
          name <- names,
          name != "",
          named_items(name, known) != [],
          do: %{kind: :goods, detail: String.trim(name)}

    prices ++ paid ++ handed
  end

  defp trade(_text, _facts), do: []

  defp allowed_prices(%{offer: %{copper: copper}}), do: [copper]
  defp allowed_prices(%{wares: wares}), do: Enum.map(wares, & &1.copper)

  # --- goods -------------------------------------------------------------------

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

  # The sentences that offer goods, and the phrases the prose hands over.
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

  # The known items that `phrase` names by name or by its last word.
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

    # "Bowl of Stew" is also "stew"; "flint and steel" stays whole.
    short? = length(words) > 1 and Enum.at(words, -2) == "of" and last not in @generic
    if short?, do: [name, last], else: [name]
  end
end

defmodule TalesForge.Game.Checks.NarrationGuard.Step do
  @moduledoc """
  The narration guard as the GM stage runs it (#833,
  `TalesForge.Game.Checks.NarrationGuard`). The guard is always on.

  On a guarded turn the GM stream is held back while the GM writes. After the
  GM reply, the check runs on the finished narration. When it finds a
  violation, the stored narration becomes the server-built trader line, the
  turn keeps the GM's own text in `gm_text` (the prose check reads it), the
  replacement is logged (turn number, what was found) and stored as a
  `turn.narration_replaced` event. When the GM streamed (`gm_streamed`), the
  text the player gets then goes out as one chunk, so the player never sees
  replaced text.
  """

  require Logger

  alias TalesForge.Characters
  alias TalesForge.Game.Checks.NarrationGuard
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Turn.State
  alias TalesForge.World.Coins

  @doc """
  True when the guard applies to `turn`: it is a clarify turn, a turn with
  no booked trade, or a price question to a seller (#989).
  """
  @spec guarded?(State.t()) :: boolean()
  def guarded?(%State{} = turn) do
    NarrationGuard.applies?(turn.intent.clarify, record(turn)) or trade(turn) != nil
  end

  @doc """
  Writes `narration` with `call`, which gets the GM stream callback. On a
  guarded turn the callback holds the text back, and the check runs on the
  finished narration. A failed GM call halts the turn with `{:failed, reason}`.
  """
  @spec narrate(State.t(), ((term() -> term()) -> term())) :: State.t()
  def narrate(%State{adapters: adapters, session: session} = turn, call) do
    if guarded?(turn) do
      ref = make_ref()
      me = self()
      narration = call.(fn _chunk -> send(me, {ref, :streamed}) end)
      check(%{turn | narration: narration, gm_streamed: streamed?(ref, false)})
    else
      failed(%{turn | narration: call.(&adapters.stream.(session.id, &1))})
    end
  end

  # True when the GM stream callback ran; reads all its messages.
  defp streamed?(ref, seen) do
    receive do
      {^ref, :streamed} -> streamed?(ref, true)
    after
      0 -> seen
    end
  end

  defp check(%State{narration: {:ok, _}} = turn) do
    turn = guarded_check(turn)
    if turn.gm_streamed, do: release(turn)
    turn
  end

  defp check(%State{} = turn), do: failed(turn)

  defp failed(%State{narration: {:error, reason}} = turn), do: State.halt(turn, {:failed, reason})
  defp failed(turn), do: turn

  defp guarded_check(%State{narration: {:ok, gm_result}} = turn) do
    facts = facts(turn)

    case NarrationGuard.check(gm_result.narrative, facts) do
      [] ->
        turn

      found ->
        Logger.warning(
          "narration replaced session=#{turn.session.id} turn=#{turn.number} " <>
            "found=#{inspect(Enum.map(found, &{&1.kind, &1.detail}))}"
        )

        line = NarrationGuard.replacement(facts)
        turn = %{turn | narration: {:ok, %{gm_result | narrative: line}}}
        put_event(%{turn | gm_text: gm_result.narrative}, found)
    end
  end

  defp release(%State{adapters: adapters, session: session, narration: {:ok, gm_result}}),
    do: adapters.stream.(session.id, {:text, gm_result.narrative})

  defp record(%State{outcome: %{board: board}}), do: Map.get(board, :outcome)
  defp record(%State{}), do: nil

  defp facts(%State{} = turn) do
    board = turn.outcome.board
    clarify = if is_map(turn.intent.clarify), do: turn.intent.clarify, else: %{}
    stock = Chronicle.Cast.stock(turn.session.id, List.wrap(board.world["present_npcs"]))
    speaker = if Map.has_key?(stock, clarify["npc_id"]), do: clarify["npc_id"]
    trade = trade(turn)

    %{
      clarify: turn.intent.clarify,
      record: Map.get(board, :outcome),
      balance: Coins.coin_total_copper(get_in(board.world, ["character", "coins"]) || %{}),
      stock: wares(stock, speaker),
      trader:
        (trade && trade.seller) || clarify["npc"] ||
          trader_name(speaker || seller(stock), turn.cast),
      catalogue: Characters.item_catalogue(),
      trade: trade
    }
  end

  # The seller's reply to a price question in this turn's `/say` (#989), or nil.
  defp trade(%State{} = turn) do
    case Chronicle.Say.read(turn) do
      %{trade: trade} -> trade
      _no_say -> nil
    end
  end

  # The trader who speaks: the clarify trader, else the first present NPC
  # with stock on the chronicle (#920), else nil (then the narrator speaks).
  defp wares(stock, nil), do: Enum.concat(Map.values(stock))
  defp wares(stock, speaker), do: stock[speaker]

  defp seller(stock), do: Enum.find_value(stock, fn {id, items} -> items != [] && id end)

  defp trader_name(nil, _cast), do: nil
  defp trader_name(id, cast), do: (cast[id] && cast[id].name) || id

  defp put_event(%State{outcome: %{board: board} = outcome} = turn, found) do
    world = board.world

    event = %{
      "kind" => "turn.narration_replaced",
      "actor" => "server",
      "player_aware" => false,
      "tick" => world["world_tick"] || 0,
      "location_id" => world["location_id"],
      "payload" => %{
        "turn" => turn.number,
        "found" => Enum.map(found, &%{"kind" => Atom.to_string(&1.kind), "detail" => &1.detail})
      }
    }

    %{turn | outcome: %{outcome | board: %{board | events: board.events ++ [event]}}}
  end
end
