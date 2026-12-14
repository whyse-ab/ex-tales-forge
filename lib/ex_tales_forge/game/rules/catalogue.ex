defmodule TalesForge.Game.Rules.Catalogue.Act do
  @moduledoc """
  One catalogue v2 action (`TalesForge.Game.Rules.Catalogue.apply/2`): the
  resolved `handler`, the player's words (`text`) and the target NPC's
  profile (`npc`, for `give`).
  """

  defstruct handler: nil, text: "", npc: nil

  @type t :: %__MODULE__{handler: struct() | map() | nil, text: String.t(), npc: map() | nil}
end

defmodule TalesForge.Game.Rules.Catalogue do
  @moduledoc """
  The mechanics of the catalogue v2 actions (`JEV_CATALOGUE_V2`, turn
  pipeline design §8 step 5; decision 2026-10-12 "catalogue v2 rules"):

    * `work` — pays the unskilled wage (`TalesForge.Game.Rules.Economy.unskilled_wage/1`,
      3c per game hour) for the hours worked. Coins only: no skill roll, no
      item, no growth.
    * `equip` — marks an item the character carries as equipped (or not).
    * `give` — gives an item or coin to a present NPC, with nothing back.
      The NPC can refuse because of their traits (`refuses_gift?/1`).
    * the manner adverbs (`manner/1`) change the time and the roll.

  All functions are pure. The tables are **PROVISIONAL**.
  """

  alias TalesForge.Game.Rules.Catalogue.Act
  alias TalesForge.Game.Rules.Economy
  alias TalesForge.Game.Trade.Inventory
  alias TalesForge.World.Clock
  alias TalesForge.World.Prices

  @manners %{
    "quickly" => %{time: 0.5, roll: -2, stealth: false},
    "carefully" => %{time: 1.5, roll: 2, stealth: false},
    "quietly" => %{time: 1.25, roll: 1, stealth: true}
  }

  @no_manner %{time: 1.0, roll: 0, stealth: false}

  # Speech handlers: "quietly" with ask, say or tell is private speech, with
  # no modifier.
  @speech_handlers ~w(speak)

  @unequip ~r/\b(take off|takes off|remove|removes|unequip|sheathe|sheathes|put away|puts away)\b/i

  @doc """
  The modifiers of a manner adverb (PROVISIONAL table): the time factor, the
  roll modifier and the stealth mode. With speech, a manner has no modifier.

      iex> TalesForge.Game.Rules.Catalogue.manner("quickly")
      %{time: 0.5, roll: -2, stealth: false}
      iex> TalesForge.Game.Rules.Catalogue.manner("quietly", "speak")
      %{time: 1.0, roll: 0, stealth: false}
      iex> TalesForge.Game.Rules.Catalogue.manner(nil)
      %{time: 1.0, roll: 0, stealth: false}
  """
  @spec manner(String.t() | atom() | nil, String.t() | nil) :: %{
          time: float(),
          roll: integer(),
          stealth: boolean()
        }
  def manner(manner, handler \\ nil)
  def manner(_manner, handler) when handler in @speech_handlers, do: @no_manner

  def manner(manner, _handler) when is_atom(manner) and not is_nil(manner),
    do: manner(Atom.to_string(manner))

  def manner(manner, _handler), do: Map.get(@manners, manner, @no_manner)

  @doc """
  The ticks of an action after the manner's time factor (at least 1).

      iex> TalesForge.Game.Rules.Catalogue.scale_ticks(4, %{time: 0.5})
      2
      iex> TalesForge.Game.Rules.Catalogue.scale_ticks(1, %{time: 0.5})
      1
  """
  @spec scale_ticks(non_neg_integer(), map()) :: non_neg_integer()
  def scale_ticks(0, _manner), do: 0
  def scale_ticks(ticks, %{time: factor}), do: max(1, round(ticks * factor))

  @doc """
  The wage for `ticks` of work in `world`: the unskilled wage per game hour,
  for each whole hour (at least one).

      iex> TalesForge.Game.Rules.Catalogue.wage(%{}, 8)
      6
      iex> TalesForge.Game.Rules.Catalogue.wage(%{}, 1)
      3
  """
  @spec wage(map(), non_neg_integer()) :: pos_integer()
  def wage(world, ticks) do
    hours = max(1, div(ticks, Clock.ticks_per_hour()))
    Economy.unskilled_wage(world) * hours
  end

  @doc """
  True when the NPC refuses a gift (PROVISIONAL rule, decision 2026-10-12
  rule 1): a disagreeable NPC (agreeableness 3 or lower) who does not like the
  character yet (relationship 0 or lower). `npc` is the NPC's profile
  (`TalesForge.Characters.notice_profiles/2`): its `"relationship"` is read
  from the NPC's fact when the profile is built.

      iex> TalesForge.Game.Rules.Catalogue.refuses_gift?(%{"personality_traits" => %{"agreeableness" => 2}, "relationship" => 0.0})
      true
      iex> TalesForge.Game.Rules.Catalogue.refuses_gift?(%{"personality_traits" => %{"agreeableness" => 8}})
      false
  """
  @spec refuses_gift?(map() | nil) :: boolean()
  def refuses_gift?(%{} = npc) do
    agreeableness = get_in(npc, ["personality_traits", "agreeableness"])
    relationship = npc["relationship"] || 0

    is_number(agreeableness) and agreeableness <= 3 and relationship <= 0
  end

  def refuses_gift?(_npc), do: false

  @doc """
  True when an NPC refuses to trade with the character (decision 2026-10-12,
  item 1). **PROVISIONAL:** a relationship of -3 or lower, or an
  agreeableness of 2 or lower with a relationship below 0. `npc` is the NPC's
  profile, as for `refuses_gift?/1`.

      iex> TalesForge.Game.Rules.Catalogue.refuses_trade?(%{"relationship" => -3.0})
      true
      iex> TalesForge.Game.Rules.Catalogue.refuses_trade?(%{"personality_traits" => %{"agreeableness" => 2}, "relationship" => -0.5})
      true
      iex> TalesForge.Game.Rules.Catalogue.refuses_trade?(%{"personality_traits" => %{"agreeableness" => 2}, "relationship" => 0.0})
      false
  """
  @spec refuses_trade?(map() | nil) :: boolean()
  def refuses_trade?(%{} = npc) do
    agreeableness = get_in(npc, ["personality_traits", "agreeableness"])
    relationship = npc["relationship"] || 0

    relationship <= -3 or (is_number(agreeableness) and agreeableness <= 2 and relationship < 0)
  end

  def refuses_trade?(_npc), do: false

  @doc """
  Applies the catalogue v2 action `act` (its handler, the player's words and,
  for `give`, the target NPC's profile) to `world`. Returns `{world, result}`;
  `result` is `{:ok, details}`, `{:error, reason}` (the action is rejected
  and the world does not change) or `nil` for other handlers.
  """
  @spec apply(map(), Act.t()) :: {map(), {:ok, map()} | {:error, String.t()} | nil}
  def apply(world, %Act{handler: %{handler: "work", state_hints: hints}}) do
    pay = wage(world, hints["ticks"] || Clock.ticks_per_hour())
    {update_coins(world, pay), {:ok, %{applied: [%{"kind" => "wage", "copper" => pay}]}}}
  end

  def apply(world, %Act{handler: %{handler: "equip", target: target}, text: text}) do
    items = carried(world)

    case Inventory.resolve_item_id(target || "", items) || item_in_text(text, items) do
      nil ->
        {world, {:error, "The character does not carry that item."}}

      item_id ->
        on = not Regex.match?(@unequip, text)

        {put_in(world, ["character", "inventory"], set_equipped(items, item_id, on)),
         {:ok, %{applied: [%{"kind" => "equip", "item_id" => item_id, "equipped" => on}]}}}
    end
  end

  def apply(world, %Act{handler: %{handler: "give", target: npc_id}, npc: npc} = act) do
    cond do
      npc_id not in List.wrap(world["present_npcs"]) ->
        {world, {:error, "Nobody by that name is here to take it."}}

      refuses_gift?(npc) ->
        {world, {:error, "#{(npc || %{})["name"] || npc_id} refuses the gift."}}

      true ->
        give(world, npc_id, act.text)
    end
  end

  def apply(world, %Act{}), do: {world, nil}

  defp set_equipped(items, item_id, on) do
    Enum.map(items, fn
      %{"id" => ^item_id} = item -> Map.put(item, "equipped", on)
      item -> item
    end)
  end

  defp give(world, npc_id, text) do
    items = carried(world)

    case {item_in_text(text, items), Inventory.parse_copper_hint(text)} do
      {item_id, _} when is_binary(item_id) ->
        {put_in(world, ["character", "inventory"], Inventory.remove_item(items, item_id)),
         given(%{"item_id" => item_id}, npc_id)}

      {nil, amount} when is_integer(amount) and amount > 0 ->
        give_coin(world, npc_id, amount)

      _ ->
        {world, {:error, "The character does not carry that."}}
    end
  end

  defp give_coin(world, npc_id, amount) do
    if Prices.coin_total_copper(purse(world)) >= amount,
      do: {update_coins(world, -amount), given(%{"copper" => amount}, npc_id)},
      else: {world, {:error, "The character does not have #{amount}c."}}
  end

  defp given(detail, npc_id),
    do: {:ok, %{applied: [Map.merge(%{"kind" => "give", "to" => npc_id}, detail)]}}

  defp item_in_text(text, items) do
    words = text |> String.downcase()

    Enum.find_value(items, fn item ->
      name = String.downcase(item["name"] || item["id"])
      if String.contains?(words, name), do: item["id"]
    end)
  end

  defp carried(world),
    do: Inventory.normalize_items(get_in(world, ["character", "inventory"]) || [])

  defp purse(world), do: get_in(world, ["character", "coins"]) || %{}

  defp update_coins(world, delta) do
    coins = purse(world)

    updated =
      if delta >= 0,
        do: Prices.add_coins(coins, delta),
        else: Prices.deduct_coins(coins, -delta)

    put_in(world, ["character", "coins"], updated)
  end
end

defmodule TalesForge.Game.Rules.Economy do
  @moduledoc """
  World economy values that come from the labour-anchored price formula
  (`priv/rules/economy.md`, "In Our System"): **1c = ~20 minutes of unskilled
  work**. One hour of unskilled labour goes through the formula:
  60 / 20 = **3 copper per hour**.

  The world config holds the value (`unskilled_wage_copper_per_hour` in the
  adventure front matter, copied to `world_state["economy"]`). A world
  without the key uses the formula. Modifiers for skill, danger and region
  come later (`docs/decisions.md`, 2026-10-12).
  """

  @unskilled_minutes_per_copper 20

  @doc """
  The unskilled hourly wage in copper.

      iex> TalesForge.Game.Rules.Economy.unskilled_wage(%{})
      3
      iex> TalesForge.Game.Rules.Economy.unskilled_wage(%{"economy" => %{"unskilled_wage_copper_per_hour" => 4}})
      4
  """
  @spec unskilled_wage(map()) :: pos_integer()
  def unskilled_wage(world) when is_map(world) do
    case get_in(world, ["economy", "unskilled_wage_copper_per_hour"]) do
      wage when is_integer(wage) and wage > 0 -> wage
      _ -> formula_wage()
    end
  end

  @doc "The wage from the formula: 60 minutes / #{@unskilled_minutes_per_copper} minutes per copper."
  @spec formula_wage() :: pos_integer()
  def formula_wage, do: div(60, @unskilled_minutes_per_copper)
end
