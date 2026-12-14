defmodule TalesForge.World.Prices do
  @moduledoc """
  World agents round 2: prices come from code, not from the GM.

  After the rules step, for the price facts of the place the character is in
  (and the persons present) that the player's words mention:

  - if the action pays ("I pay for the room", "I slide two coppers over",
    "Five copper it is"), the server charges the listed price from the
    character's coins: `Purchase: Bowl of stew, 5 copper, paid`; the amount
    handed over can pick the item when it isn't named;
  - if the character can't afford it: `... not paid (has 3 copper)`;
  - otherwise it is a price the GM must quote: `Price: Private room, one night, 3 silver`.

  A purchase the inventory handler already made from an NPC's stock (coins went
  down this turn) is reported as is and nothing is charged twice.

  The lines go to the GM in the per-turn section (`prompt_section/1`) only.
  Pure functions: the caller puts the returned world into the turn's board.
  """

  alias TalesForge.World.Coins

  @max_items 3
  # Only explicit payment: "I'll take the room" or "I'll have the stew" accept
  # an offer, and the coins usually follow in a later turn.
  @pay ~r/\b(pay|pays|paid|paying|buy|buys|bought|purchase|purchases)\b/i
  @hand_over ~r/\b(slide|slides|slid|place|places|hand|hands|count out|counts out|set down|sets down|offer|offers|give|gives|push|pushes)\b/i
  @coin_word ~r/\b(copper|coppers|silver|silvers|gold|coin|coins)\b/i
  @amount ~r/\b(\d+|a|one|two|three|four|five|six|seven|eight|nine|ten)\s+(copper|coppers|silver|silvers|gold)\b/i

  defmodule Turn do
    @moduledoc """
    The turn a price is read from: the session state before the rules step
    (`world_before`), the player's text and the played action.
    """
    defstruct [:world_before, :raw_action, :player_action]

    @typedoc "The turn a price is read from."
    @type t :: %__MODULE__{
            world_before: map(),
            raw_action: String.t(),
            player_action: struct() | nil
          }
  end

  @doc """
  Resolves this turn's prices. `world` is the session state after the rules
  step; `turn` has the state before it. Returns `{world, lines}`.
  """
  @spec resolve([TalesForge.World.agent()], map(), Turn.t()) :: {map(), [String.t()]}
  def resolve(agents, world, %Turn{player_action: player_action} = turn) do
    spent = coins(turn.world_before) - coins(world)

    if spent > 0 and bought?(player_action) do
      item = Map.get(primary(player_action).parameters || %{}, "item_id") || "item"
      {world, ["Purchase: #{item}, #{money(spent)}, paid (server, from the seller's stock)"]}
    else
      quoted(price_facts(agents), world, turn)
    end
  end

  # The prices named this turn: paid when the player pays, else quoted.
  defp quoted(facts, world, %Turn{raw_action: raw_action} = turn) do
    pay? = payment?(raw_action, turn.player_action)

    # When paying, the things paid for are the ones named outside questions
    # ("I'll pay for the room. Is the stew good?" buys the room only).
    named_in = if pay?, do: Enum.join(statements(raw_action), " "), else: raw_action
    named = mentioned(facts, named_in)

    if(pay?, do: by_amount(named, facts, amount(raw_action)), else: named)
    |> Enum.take(@max_items)
    |> Enum.reduce({world, []}, fn fact, {w, lines} ->
      {w, line} = resolve_one(w, fact, pay?)
      {w, lines ++ [line]}
    end)
  end

  defp resolve_one(world, fact, true) do
    have = coins(world)
    price = fact["copper"]

    if have >= price do
      world =
        update_in(world, ["character"], fn c ->
          Map.put(
            c || %{},
            "coins",
            Coins.deduct_coins(Map.get(c || %{}, "coins", %{}), price)
          )
        end)

      {world, "Purchase: #{fact["item"]}, #{money(price)}, paid (server)"}
    else
      {world, "Purchase: #{fact["item"]}, #{money(price)}, not paid (has #{money(have)})"}
    end
  end

  defp resolve_one(world, fact, false),
    do: {world, "Price: #{fact["item"]}, #{money(fact["copper"])}"}

  @doc false
  @spec price_facts([TalesForge.World.agent()]) :: [map()]
  def price_facts(agents) do
    agents
    |> Enum.filter(&(&1.role in [:here, :present]))
    |> Enum.flat_map(& &1.facts)
    |> Enum.filter(
      &(&1["kind"] == "price" and is_integer(&1["copper"]) and is_binary(&1["item"]))
    )
  end

  @doc false
  @spec mentioned([map()], String.t()) :: [map()]
  def mentioned(facts, raw_action) do
    text = String.downcase(to_string(raw_action))

    Enum.filter(facts, fn fact ->
      # "not_when": phrases that use an alias for something else ("the common room").
      text = Enum.reduce(fact["not_when"] || [], text, &String.replace(&2, &1, " "))

      Enum.any?(fact["aliases"] || [String.downcase(fact["item"])], fn a ->
        Regex.match?(~r/\b#{Regex.escape(String.downcase(a))}s?\b/, text)
      end)
    end)
  end

  # The amount the player hands over can name what they pay for: "I place
  # five copper coins on the bar" (the stew), "counting out three silver and
  # five copper" for the room and the bowl they mention. When the items named
  # cost less than the amount, the smallest set of priced things here that
  # contains them and costs exactly that amount is used; when they cost more,
  # the named items that add up to it.
  defp by_amount(mentioned, _facts, nil), do: mentioned

  defp by_amount(mentioned, facts, amount) do
    case total(mentioned) do
      ^amount -> mentioned
      less when less < amount -> fill_up(mentioned, facts, amount)
      _more -> narrow_down(mentioned, amount)
    end
  end

  defp fill_up(mentioned, facts, amount) do
    facts
    |> adding_to(amount)
    |> Enum.filter(fn set -> Enum.all?(mentioned, &(&1 in set)) end)
    |> Enum.min_by(&length/1, fn -> mentioned end)
  end

  # "Two copper it is for the ale, and the stew sounds good": the ale.
  defp narrow_down(mentioned, amount) do
    mentioned
    |> adding_to(amount)
    |> Enum.reject(&(&1 == []))
    |> Enum.max_by(&length/1, fn -> mentioned end)
  end

  defp adding_to(facts, amount),
    do: facts |> combinations(@max_items) |> Enum.filter(&(total(&1) == amount))

  defp total(facts), do: facts |> Enum.map(& &1["copper"]) |> Enum.sum()

  defp combinations(_list, 0), do: [[]]
  defp combinations([], _n), do: [[]]

  defp combinations([h | t], n),
    do: Enum.map(combinations(t, n - 1), &[h | &1]) ++ combinations(t, n)

  @numbers %{"a" => 1, "one" => 1, "two" => 2, "three" => 3, "four" => 4, "five" => 5}
  @numbers Map.merge(@numbers, %{"six" => 6, "seven" => 7, "eight" => 8, "nine" => 9, "ten" => 10})
  @unit %{"copper" => 1, "silver" => 10, "gold" => 500}

  @doc false
  @spec amount(String.t()) :: non_neg_integer() | nil
  def amount(raw_action) do
    case Regex.scan(@amount, to_string(raw_action)) do
      [] ->
        nil

      found ->
        found
        |> Enum.map(fn [_, n, unit] ->
          count = @numbers[String.downcase(n)] || String.to_integer(n)
          count * @unit[unit |> String.downcase() |> String.trim_trailing("s")]
        end)
        |> Enum.sum()
    end
  end

  @doc false
  @spec payment?(String.t(), struct() | nil) :: boolean()
  def payment?(raw_action, player_action) do
    text = to_string(raw_action)
    coins_over? = Regex.match?(@hand_over, text) and Regex.match?(@coin_word, text)

    # A question ("Could I pay for a room?", "Two copper?") is still asking; a
    # statement that pays or names the amount ("Two copper it is for the ale.",
    # "I slide two coppers over. Enough?") is paying.
    bought?(player_action) or coins_over? or
      Enum.any?(statements(text), &(Regex.match?(@pay, &1) or Regex.match?(@amount, &1)))
  end

  defp statements(text) do
    ~r/(?<=[.!?;])\s+/
    |> Regex.split(to_string(text), trim: true)
    |> Enum.reject(&String.ends_with?(String.trim(&1), "?"))
  end

  defp bought?(player_action), do: action_type(player_action) in [:buy, :spend, :trade]

  defp primary(%{action: %{} = a}), do: a
  defp primary(_), do: %{action_type: nil, parameters: %{}}

  defp action_type(player_action), do: Map.get(primary(player_action), :action_type)

  defp coins(world),
    do: Coins.coin_total_copper(get_in(world || %{}, ["character", "coins"]) || %{})

  @doc "The copper in `coins` (`TalesForge.World.Coins.coin_total_copper/1`)."
  @spec coin_total_copper(map() | term()) :: integer()
  def coin_total_copper(coins), do: Coins.coin_total_copper(coins)

  @doc "`coins` with `amount_copper` taken away (`TalesForge.World.Coins.deduct_coins/2`)."
  @spec deduct_coins(map(), non_neg_integer()) :: map()
  def deduct_coins(coins, amount_copper), do: Coins.deduct_coins(coins, amount_copper)

  @doc "`coins` with `amount_copper` added (`TalesForge.World.Coins.add_coins/2`)."
  @spec add_coins(map(), integer()) :: map()
  def add_coins(coins, amount_copper), do: Coins.add_coins(coins, amount_copper)

  @doc """
  The same coins converted up to gold, silver and copper
  (`TalesForge.World.Coins.normalize_coins/1`).

      iex> TalesForge.World.Prices.normalize_coins(%{"gold" => 0, "silver" => 20, "copper" => 300})
      %{"gold" => 1, "silver" => 0, "copper" => 0}
      iex> TalesForge.World.Prices.normalize_coins(%{"silver" => 100, "copper" => 505})
      %{"gold" => 3, "silver" => 0, "copper" => 5}
  """
  @spec normalize_coins(map() | nil) :: %{String.t() => non_neg_integer()}
  def normalize_coins(coins), do: Coins.normalize_coins(coins)

  @doc """
  Copper as the coins a person would say.

      iex> TalesForge.World.Prices.money(30)
      "3 silver"
      iex> TalesForge.World.Prices.money(535)
      "1 gold 3 silver 5 copper"
      iex> TalesForge.World.Prices.money(0)
      "0 copper"
  """
  @spec money(non_neg_integer()) :: String.t()
  def money(copper) when is_integer(copper) do
    coins = Coins.normalize_coins(%{"copper" => copper})

    said =
      for unit <- ~w(gold silver copper), coins[unit] > 0, do: "#{coins[unit]} #{unit}"

    if said == [], do: "0 copper", else: Enum.join(said, " ")
  end
end
