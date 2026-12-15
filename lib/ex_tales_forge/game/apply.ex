defmodule TalesForge.Game.Apply do
  @moduledoc """
  Stage 3 rules that apply the outcome of sleep, pay and move to the state
  (`TURN_APPLY_OUTCOMES=on`, `TalesForge.Ops.Config.turn_apply_outcomes?/0`).
  All functions are pure.

    * `spend_copper/1` — the amount of a payment with no
      `amount_copper`: a coin amount in the text ("two silver", "3c"),
      else the price of a known service (room, ale, meal).
    * `put_spend_amount/2` — writes that amount into the played action.
    * `put_lodging_payee/3` — a nameless room payment pays the present innkeep.
    * `sleep_after_lodging/3` — "I pay for a room and go to sleep" also
      plays the sleep: eight hours with a paid bed, one hour without one.
    * `unpaid_sleep/1` — the payment failed, so the sleep is one hour.
    * `item_buy/3` — a purchase whose target is an item ("ale_mug") gets
      that item, and the seller is the person here who has it in stock.

  A character changes place only with `/go` on the fact ledger (#947).

  The rules that tell a person's words from a place's take the scene as
  `{world, cast}`: the world state and the session's GM characters
  (`TalesForge.Characters.Cast`).

  The service prices come from `priv/rules/economy.md` ("Ale 2c", "Common
  meal 5c", "Private room 3s/night"). They are provisional values.
  """

  alias TalesForge.Characters.Cast
  alias TalesForge.Game.Actions.ActionResult
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Rules.Rest
  alias TalesForge.World.Clock

  @copper_per %{"c" => 1, "copper" => 1, "s" => 10, "silver" => 10, "g" => 500, "gold" => 500}
  @numbers %{
    "a" => 1,
    "an" => 1,
    "one" => 1,
    "two" => 2,
    "three" => 3,
    "four" => 4,
    "five" => 5,
    "six" => 6,
    "seven" => 7,
    "eight" => 8,
    "nine" => 9,
    "ten" => 10
  }
  @coin_amount ~r/\b(\d+|a|an|one|two|three|four|five|six|seven|eight|nine|ten)[\s-]*(c|copper|s|silver|g|gold)\b/iu

  @service_names [
    {~r/\b(room|rooms|bed|beds|lodging|lodgings|night's stay)\b/iu, "a room for the night", 30},
    {~r/\b(meal|supper|dinner|stew|breakfast)\b/iu, "a meal", 5},
    {~r/\b(ale|beer|mug)\b/iu, "a mug of ale", 2}
  ]

  @doc """
  The copper of a payment, read from `text`. A coin amount wins; else the
  price of a room; else 0.

  ## Examples

      iex> TalesForge.Game.Apply.spend_copper("I pay Marta two silver")
      20
      iex> TalesForge.Game.Apply.spend_copper("I pay 3c for bread")
      3
      iex> TalesForge.Game.Apply.spend_copper("I pay for a room and go to sleep")
      30
      iex> TalesForge.Game.Apply.spend_copper("I pay for an ale")
      0
      iex> TalesForge.Game.Apply.spend_copper("I pay my respects")
      0
  """
  @spec spend_copper(String.t() | nil) :: non_neg_integer()
  def spend_copper(text) when is_binary(text) do
    case Regex.run(@coin_amount, text) do
      [_, count, unit] -> count_value(count) * Map.fetch!(@copper_per, String.downcase(unit))
      nil -> service_price(text)
    end
  end

  def spend_copper(_text), do: 0

  defp count_value(count) do
    case Integer.parse(count) do
      {n, ""} -> n
      _ -> Map.fetch!(@numbers, String.downcase(count))
    end
  end

  # Only a room has a price with no seller's stock (`@service_names`); an
  # ale or a meal is bought with /buy on the fact ledger (#920).
  defp service_price(text) do
    {words, _name, price} = hd(@service_names)
    if Regex.match?(words, text), do: price, else: 0
  end

  @doc """
  Writes the amount of `spend_copper/1` into a spend action with no positive
  `amount_copper`. Other actions do not change.
  """
  @spec put_spend_amount(PlayerAction.t(), ActionResult.t()) ::
          {PlayerAction.t(), ActionResult.t()}
  def put_spend_amount(
        %PlayerAction{action: %{action_type: :spend} = action} = player_action,
        %ActionResult{handler: "inventory"} = handler
      ) do
    params = action.parameters || %{}

    if is_integer(params["amount_copper"]) and params["amount_copper"] > 0 do
      {player_action, handler}
    else
      params = Map.put(params, "amount_copper", spend_copper(player_action.overall_intent))
      hints = Map.put(handler.state_hints || %{}, "parameters", params)
      {put_in(player_action.action.parameters, params), %{handler | state_hints: hints}}
    end
  end

  def put_spend_amount(player_action, handler), do: {player_action, handler}

  @doc """
  A room payment that names no one pays the present innkeep: the person in
  `cast` whose role is `"innkeep"` and who is in the world's `"present_npcs"`.
  If none is present, the target stays unset and the spend is refused
  (`TalesForge.Game.Apply.unpaid_sleep/1` then covers the short sleep).
  `TalesForge.Game.Rules.TurnRules.lodging_seller?/2` only tells whether the place
  is a rest place with anyone present; it does not name a host. Other
  actions do not change.
  """
  @spec put_lodging_payee(PlayerAction.t(), map(), Cast.t()) :: PlayerAction.t()
  def put_lodging_payee(
        %PlayerAction{action: %{action_type: :spend, target: nil}} = pa,
        world,
        cast
      ) do
    if Rest.lodging_then_sleep?(pa.overall_intent) do
      put_in(
        pa.action.target,
        Enum.find(List.wrap(world["present_npcs"]), &match?(%{role: "innkeep"}, cast[&1]))
      )
    else
      pa
    end
  end

  def put_lodging_payee(player_action, _world, _cast), do: player_action

  @doc """
  Makes the target of a purchase its item when the target is not a person.
  Jev gives a purchase the item as its target ("ale_mug"), and the inventory
  step reads the target as the seller. The seller is then the person here
  who has the item in stock. Other actions do not change.

  Gentry's playtest sessions 141e1b85 and 1c82f268 on 2026-10-13: "I buy an
  ale" was a purchase with target `ale_mug`, and it cost 0c.

  ## Examples

      iex> alias TalesForge.Game.Actions.{ActionResult, PlayerAction, SingleAction}
      iex> pa = %PlayerAction{overall_intent: "I buy an ale",
      ...>   action: %SingleAction{action_type: :buy, target: "ale_mug", parameters: %{}}}
      iex> h = %ActionResult{handler: "inventory", target: "ale_mug", state_hints: %{}}
      iex> cast = %{"marta_kellen" => %TalesForge.Characters.GameCharacter{slug: "marta_kellen"}}
      iex> {listed, _h} = TalesForge.Game.Apply.item_buy(pa, h, cast)
      iex> {listed.action.target, listed.action.parameters["item_id"]}
      {nil, "ale_mug"}
      iex> from_marta = %{pa | action: %{pa.action | target: "marta_kellen"}}
      iex> TalesForge.Game.Apply.item_buy(from_marta, h, cast) == {from_marta, h}
      true
  """
  @spec item_buy(PlayerAction.t(), ActionResult.t(), Cast.t()) ::
          {PlayerAction.t(), ActionResult.t()}
  def item_buy(
        %PlayerAction{action: %{action_type: :buy, target: target} = action} = player_action,
        %ActionResult{handler: "inventory"} = handler,
        cast
      )
      when is_binary(target) and target != "" do
    params = action.parameters || %{}
    item? = params["item_id"] in [nil, ""] and not person?(cast, target)

    if item?,
      do: listed({player_action, handler}, params, target),
      else: {player_action, handler}
  end

  def item_buy(player_action, handler, _cast), do: {player_action, handler}

  defp listed({player_action, handler}, params, target) do
    params = Map.put(params, "item_id", target)
    hints = Map.put(handler.state_hints || %{}, "parameters", params)
    action = %{player_action.action | target: nil, parameters: params}

    {%{player_action | action: action}, %{handler | state_hints: hints}}
  end

  defp person?(cast, target), do: Map.has_key?(cast, target)

  @doc """
  Adds the sleep of "I pay for a room and go to sleep" to the handler as
  `"sleep_ticks"`: until the next morning at a rest place
  (`Clock.ticks_to_morning/1`), one hour elsewhere. A
  rejected payment also gets one hour, because the character sleeps without
  a bed. Other actions do not change.

  ## Examples

      iex> alias TalesForge.Game.Actions.ActionResult
      iex> world = %{"location_id" => "inn", "world_tick" => 41, "locations" => %{"inn" => %{"name" => "The Inn"}}}
      iex> h = %ActionResult{handler: "inventory", state_hints: %{}}
      iex> TalesForge.Game.Apply.sleep_after_lodging(h, world, "I pay for a room and go to sleep").state_hints["sleep_ticks"]
      63
      iex> TalesForge.Game.Apply.sleep_after_lodging(h, world, "I pay for an ale").state_hints
      %{}
  """
  @spec sleep_after_lodging(ActionResult.t(), map(), String.t() | nil) :: ActionResult.t()
  def sleep_after_lodging(%ActionResult{} = handler, world, text) do
    if Rest.lodging_then_sleep?(text) do
      now = world["world_tick"] || Clock.default_start_tick()

      ticks =
        if Rest.rest_place?(world, world["location_id"]) and
             handler.state_hints["rejected"] != true,
           do: Clock.ticks_to_morning(now),
           else: Clock.ticks_per_hour()

      %{
        handler
        | notes: handler.notes <> " " <> sleep_note(ticks) <> wake_note(now + ticks),
          state_hints: Map.put(handler.state_hints || %{}, "sleep_ticks", ticks)
      }
    else
      handler
    end
  end

  # The GM narrates the time of day at which the character wakes: the clock
  # of the sheet. Gentry's playtest session 11f60fb5 on 2026-10-13: the prose
  # said dawn and the clock said witching hour.
  defp wake_note(tick),
    do: " The character wakes at #{Clock.format(tick)}. Narrate this time of day, not another."

  @doc """
  The sleep after a failed payment: one hour, with no paid bed. A handler
  with no `"sleep_ticks"` does not change.
  """
  @spec unpaid_sleep(ActionResult.t()) :: ActionResult.t()
  def unpaid_sleep(%ActionResult{state_hints: %{"sleep_ticks" => _} = hints} = handler) do
    short = Clock.ticks_per_hour()

    %{
      handler
      | notes: handler.notes <> " The payment failed. " <> sleep_note(short),
        state_hints: Map.put(hints, "sleep_ticks", short)
    }
  end

  def unpaid_sleep(handler), do: handler

  defp sleep_note(ticks) do
    if ticks > Clock.ticks_per_hour(),
      do: "Then the character sleeps in the paid bed until the morning.",
      else: "The character has no paid bed. Narrate a short rest of about one hour."
  end

  @doc """
  QA 2026-10-14 08:57: "I wait until dusk" waits to the named time of day
  (`TalesForge.World.Clock.ticks_until/2`), not the default hour. The
  wait handler gets those ticks and a note with the new clock.

      iex> h = %TalesForge.Game.Actions.ActionResult{handler: "wait", state_hints: %{"ticks" => 4}}
      iex> TalesForge.Game.Apply.wait_until(h, %{"world_tick" => 104}, "I wait until dusk.").state_hints
      %{"ticks" => 32}
  """
  @spec wait_until(ActionResult.t(), map(), String.t() | nil) :: ActionResult.t()
  def wait_until(%ActionResult{handler: "wait"} = handler, world, text) when is_binary(text) do
    tick = Map.get(world, "world_tick", Clock.default_start_tick())

    case Clock.ticks_until(text, tick) do
      nil ->
        handler

      ticks ->
        ticks = Clock.clamp_wait(ticks)

        %{
          handler
          | notes:
              "Wait #{ticks} ticks, until #{Clock.format(tick + ticks)}. Narrate that time of day.",
            state_hints: Map.put(handler.state_hints || %{}, "ticks", ticks)
        }
    end
  end

  def wait_until(handler, _world, _text), do: handler

  @doc """
  QA 2026-10-14 08:57: the GM quoted a room at "eight silver", the server
  charged 30c, and later the GM said "three silver". The server prices of the
  services (`spend_copper/1`) were not in the turn data. At a rest place
  (`TalesForge.Game.Rules.Rest.rest_place?/2`), a text that names a service adds
  the server price to the handler notes, so the GM quotes that price.

      iex> h = %TalesForge.Game.Actions.ActionResult{handler: "narrate", notes: "No check."}
      iex> world = %{"location_id" => "inn", "locations" => %{"inn" => %{"tags" => ["inn"]}}}
      iex> TalesForge.Game.Apply.service_prices(h, world, "How much is a room?").notes
      "No check. Server price: a room for the night costs 3 silver (30c). Quote only this price."
  """
  @spec service_prices(ActionResult.t(), map(), String.t() | nil) :: ActionResult.t()
  def service_prices(%ActionResult{} = handler, world, text) when is_binary(text) do
    lines =
      for {words, name, copper} <- @service_names, Regex.match?(words, text) do
        "Server price: #{name} costs #{coin_words(copper)}."
      end

    if lines == [] or not Rest.rest_place?(world, world["location_id"]) do
      handler
    else
      note = Enum.join(lines, " ") <> " Quote only this price."
      %{handler | notes: Enum.join(Enum.reject([handler.notes, note], &(&1 in [nil, ""])), " ")}
    end
  end

  def service_prices(handler, _world, _text), do: handler

  defp coin_words(copper) when rem(copper, 10) == 0, do: "#{div(copper, 10)} silver (#{copper}c)"
  defp coin_words(copper), do: "#{copper} copper"
end
