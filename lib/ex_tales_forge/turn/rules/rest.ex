defmodule TalesForge.Turn.Rules.Rest do
  @moduledoc """
  Where a character can sleep, and what a sleep request does elsewhere.

  A long sleep (eight hours, `TalesForge.World.Clock.parse_duration/1`)
  happens only at a rest place. A rest place is a location whose world data
  says that it gives beds: an inn, a tavern or a lodging house (by its id,
  name, aliases or the first words of its blurb), or a place with a bed, cot,
  bunk or bedroll in its fixtures.

  At other places a sleep request is a short wait of one hour, and the GM
  gets the note that there is no bed here. Gentry's session 0caf18f5 on
  2026-10-12: "I pay for a room and go to sleep" in Crossroads Square moved
  the clock from dusk to the witching hour, with no inn and no payment.

  A wait with a number ("I wait eight hours") is not a sleep request and
  stays as it is.
  """

  alias TalesForge.Game.Schemas.HandlerResult
  alias TalesForge.World.Clock
  alias TalesForge.World.Crossroads

  @lodging_word ~r/\b(inn|tavern|alehouse|lodge|lodging|lodging house|hostel|hostelry|guesthouse|guest house|boarding house|bunkhouse|barracks|dormitory|bedroom|inn room)\b/iu
  @blurb_lodging ~r/^\s*(?:an?|the)\s+(?:[\w'-]+[\s,]+){0,4}(?:inn|tavern|alehouse|lodge|lodging house|hostel|hostelry|guesthouse|boarding house|bunkhouse)\b/iu
  @bed_fixture ~r/\b(bed|beds|cot|cots|bunk|bunks|bedroll|bedrolls|pallet|hammock|straw mattress|cot room)\b/iu
  @pay_words ~r/\b(pay|pays|paid|paying|rent|rents|renting|book|books|booking|hire|hires|take|takes|get|gets|buy|buys|purchase)\b/iu
  @room_words ~r/\b(room|rooms|bed|beds|lodging|lodgings|night's stay|cot|bunk)\b/iu
  @sleep_words ~r/\b(sleep|sleeps|sleeping|asleep|nap|naps|napping|turn in|turns in|go to bed|goes to bed|retire for the night|bed down|beds down)\b/iu

  @doc """
  True when the location `location_id` in `world` is a rest place.

  ## Examples

      iex> world = %{"locations" => %{
      ...>   "weary_pilgrim" => %{"name" => "The Weary Pilgrim",
      ...>     "blurb" => "A low-ceilinged tavern smelling of woodsmoke."},
      ...>   "crossroads_square" => %{"name" => "Crossroads Square",
      ...>     "blurb" => "Mud and cobbles. The inn is nearby.", "fixtures" => ["signpost"]}}}
      iex> TalesForge.Turn.Rules.Rest.rest_place?(world, "weary_pilgrim")
      true
      iex> TalesForge.Turn.Rules.Rest.rest_place?(world, "crossroads_square")
      false
      iex> TalesForge.Turn.Rules.Rest.rest_place?(%{"locations" => %{"camp" => %{"fixtures" => ["bedroll"]}}}, "camp")
      true
  """
  @spec rest_place?(map(), String.t() | nil) :: boolean()
  def rest_place?(world, location_id) when is_map(world) and is_binary(location_id) do
    location =
      get_in(world, ["locations", location_id]) || Crossroads.location(location_id) || %{}

    lodging_name?([location_id, location["name"] | List.wrap(location["aliases"])]) or
      Regex.match?(@blurb_lodging, to_string(location["blurb"] || "")) or
      location |> Map.get("fixtures", []) |> List.wrap() |> Enum.any?(&bed_fixture?/1)
  end

  def rest_place?(_world, _location_id), do: false

  defp lodging_name?(names) do
    names
    |> Enum.filter(&is_binary/1)
    |> Enum.any?(&Regex.match?(@lodging_word, String.replace(&1, "_", " ")))
  end

  @doc """
  True when `text` asks to sleep without a number of hours or days.

  ## Examples

      iex> TalesForge.Turn.Rules.Rest.sleep_request?("I go to sleep")
      true
      iex> TalesForge.Turn.Rules.Rest.sleep_request?("I wait eight hours")
      false
      iex> TalesForge.Turn.Rules.Rest.sleep_request?("I sleep for eight hours")
      true
  """
  @spec sleep_request?(String.t() | nil) :: boolean()
  def sleep_request?(text) when is_binary(text), do: Regex.match?(@sleep_words, text)
  def sleep_request?(_text), do: false

  @doc """
  True when `text` books a bed and then sleeps: a pay or rent word, a room or
  bed word, and a sleep word ("I pay for a room and go to sleep"). The intent
  step reads such a message as the payment now and the sleep as the deferred
  action.

  ## Examples

      iex> TalesForge.Turn.Rules.Rest.lodging_then_sleep?("I pay for a room and go to sleep.")
      true
      iex> TalesForge.Turn.Rules.Rest.lodging_then_sleep?("I rent a bed for the night and turn in")
      true
      iex> TalesForge.Turn.Rules.Rest.lodging_then_sleep?("I go to sleep")
      false
      iex> TalesForge.Turn.Rules.Rest.lodging_then_sleep?("I pay for an ale")
      false
  """
  @spec lodging_then_sleep?(String.t() | nil) :: boolean()
  def lodging_then_sleep?(text) when is_binary(text) do
    Regex.match?(@pay_words, text) and Regex.match?(@room_words, text) and sleep_request?(text)
  end

  def lodging_then_sleep?(_text), do: false

  @doc """
  Makes a wait handler result obey the rest place rule.

  A sleep request of more than one hour (also "I sleep for eight hours") at a place that is not a rest place becomes a wait of one
  hour, and the notes tell the GM that there is no bed here. Other results do
  not change.

  ## Examples

      iex> alias TalesForge.Game.Schemas.HandlerResult
      iex> world = %{"location_id" => "crossroads_square",
      ...>   "locations" => %{"crossroads_square" => %{"name" => "Crossroads Square"}}}
      iex> result = %HandlerResult{handler: "wait", notes: "Wait 32 ticks.", state_hints: %{"ticks" => 32}}
      iex> short = TalesForge.Turn.Rules.Rest.apply(result, world, "I go to sleep")
      iex> short.state_hints["ticks"]
      4
      iex> short.notes =~ "no bed"
      true
      iex> TalesForge.Turn.Rules.Rest.apply(result, world, "I wait eight hours").state_hints["ticks"]
      32
  """
  @spec apply(HandlerResult.t(), map(), String.t() | nil) :: HandlerResult.t()
  def apply(
        %HandlerResult{handler: "wait", state_hints: %{"ticks" => ticks}} = result,
        world,
        text
      )
      when is_integer(ticks) and is_map(world) do
    location_id = world["location_id"]

    if ticks > Clock.ticks_per_hour() and sleep_request?(text) and
         not rest_place?(world, location_id) do
      short = Clock.ticks_per_hour()

      %HandlerResult{
        result
        | notes:
            "Wait #{short} ticks. The character asked to sleep, but there is no bed here " <>
              "(#{place_name(world, location_id)} is not an inn or another rest place). " <>
              "Narrate a short rest of about one hour; a long sleep needs a bed, such as a paid inn room.",
          state_hints: Map.put(result.state_hints, "ticks", short)
      }
    else
      result
    end
  end

  def apply(result, _world, _text), do: result

  defp bed_fixture?(fixture) when is_binary(fixture), do: Regex.match?(@bed_fixture, fixture)
  defp bed_fixture?(_fixture), do: false

  defp place_name(world, location_id) do
    get_in(world, ["locations", location_id || "", "name"]) ||
      get_in(Crossroads.location(location_id || "") || %{}, ["name"]) || location_id ||
      "this place"
  end
end

defmodule TalesForge.Turn.Rules.TurnRules do
  @moduledoc """
  Provisional turn rules (`docs/decisions.md`, 2026-10-12,
  "Turn pipeline: provisional rules"). Each rule settles a gap in the turn
  pipeline design until a full decision replaces it.

    * `minutes/1` — the game minutes of one action: the existing clock costs
      plus a placeholder for each new catalogue action. A `none_fits` turn
      does not move the clock.
    * `cap_actions/1` — at most 3 ordered actions. A 4th action is dropped,
      and the GM gets a note.
    * `same_line?/2` — an NPC repeat is an exact match after the server
      lowers the case and collapses the whitespace.
    * `lodging_seller?/2` — "pay for a room" needs someone here who rents
      rooms. Without one, stage 3 rejects the payment with the reason
      `nobody_rents_rooms/0`.

  The catalogue (design §8 step 5) and NPC memory (step 4) wire in the rules
  for the new actions and the repeat guard. This module holds the values now.
  """

  alias TalesForge.Turn.Rules.Rest
  alias TalesForge.World.Clock

  # Existing clock costs: one tick for a plain action; wait and train use
  # their own ticks. Placeholders for the catalogue v2 actions (provisional).
  @placeholder_minutes %{
    "rest" => 60,
    "work" => 60,
    "equip" => 15,
    "give" => 15,
    "none_fits" => 0
  }

  @max_actions 3

  @nobody_rents "nobody here rents rooms"

  @doc """
  The game minutes of one action type.

      iex> TalesForge.Turn.Rules.TurnRules.minutes("speak")
      15
      iex> TalesForge.Turn.Rules.TurnRules.minutes("none_fits")
      0
      iex> TalesForge.Turn.Rules.TurnRules.minutes("work")
      60
  """
  @spec minutes(String.t()) :: non_neg_integer()
  def minutes(action),
    do: Map.get(@placeholder_minutes, action, Clock.minutes_per_tick())

  @doc """
  Keeps the first 3 actions. Returns the kept actions and a GM note, or nil
  when nothing was dropped.

      iex> TalesForge.Turn.Rules.TurnRules.cap_actions([:a, :b, :c, :d])
      {[:a, :b, :c], "The player asked for more than 3 actions. Play the first 3. Do not narrate the others as done."}
      iex> TalesForge.Turn.Rules.TurnRules.cap_actions([:a])
      {[:a], nil}
  """
  @spec cap_actions(list()) :: {list(), String.t() | nil}
  def cap_actions(actions) when length(actions) > @max_actions do
    {Enum.take(actions, @max_actions),
     "The player asked for more than #{@max_actions} actions. Play the first #{@max_actions}. Do not narrate the others as done."}
  end

  def cap_actions(actions), do: {actions, nil}

  @doc """
  True when two NPC lines are the same after the server lowers the case and
  collapses the whitespace.

      iex> TalesForge.Turn.Rules.TurnRules.same_line?("Bring the  LEDGER back.", "bring the ledger back.")
      true
      iex> TalesForge.Turn.Rules.TurnRules.same_line?("Bring the ledger.", "Bring the ledger back.")
      false
  """
  @spec same_line?(String.t(), String.t()) :: boolean()
  def same_line?(a, b) when is_binary(a) and is_binary(b), do: normalise(a) == normalise(b)

  defp normalise(line), do: line |> String.downcase() |> String.split() |> Enum.join(" ")

  @doc "The reason for a room payment with nobody here who rents rooms."
  @spec nobody_rents_rooms() :: String.t()
  def nobody_rents_rooms, do: @nobody_rents

  @doc """
  True when someone here rents rooms: the place is a lodging place
  (`TalesForge.Turn.Rules.Rest.rest_place?/2`) and a person is present.
  """
  @spec lodging_seller?(map(), String.t() | nil) :: boolean()
  def lodging_seller?(world, location_id) do
    Rest.rest_place?(world, location_id) and Map.get(world, "present_npcs", []) != []
  end
end

defmodule TalesForge.Turn.Rules.WalkThenTrade do
  @moduledoc """
  A trade that walks first: "I walk to the smithy and sell my knife to
  Hilde" (Gentry, playtest v392, session 63094001 T8). The intent step
  (`TalesForge.Game.Intent`) gives the trade a `"move_to"` when the words name
  a place the character can reach in one walk (no checkpoint on the way);
  the board step (`TalesForge.Game.Turn.Board`) walks there, then trades
  there. The turn costs the walk, then the trade. Pure.
  """

  alias TalesForge.Game.Schemas.SingleAction
  alias TalesForge.Turn.Rules.Movement
  alias TalesForge.Turn.Rules.Travel
  alias TalesForge.World

  @doc """
  A trade `action` with `"move_to"` when the words (`"overall_intent"` of the intent
  `context`) name a place reachable from `"location_id"` in one walk; else
  `action` as it is.

      iex> places = %{
      ...>   "inn" => %{"name" => "The Inn", "exits" => ["smithy"]},
      ...>   "smithy" => %{"name" => "Smithy", "exits" => ["inn"]}}
      iex> at = %{"location_id" => "inn", "places" => places}
      iex> sell = %TalesForge.Game.Schemas.SingleAction{action_type: :sell, target: "smith", parameters: %{}}
      iex> TalesForge.Turn.Rules.WalkThenTrade.walk(sell, Map.put(at, "overall_intent", "I walk to the smithy and sell my knife.")).parameters
      %{"move_to" => "smithy"}
      iex> TalesForge.Turn.Rules.WalkThenTrade.walk(sell, Map.put(at, "overall_intent", "I sell my knife.")) == sell
      true
  """
  @spec walk(SingleAction.t(), map()) :: SingleAction.t()
  def walk(%SingleAction{action_type: type} = action, context)
      when type in [:buy, :sell, :trade] do
    world = %{"locations" => context["places"] || %{}}

    with {:place, id} <- World.destination(world, context, context["overall_intent"]),
         {:ok, ^id} <- Movement.route(world, context["location_id"], id),
         do: %{action | parameters: Map.put(action.parameters || %{}, "move_to", id)},
         else: (_ -> action)
  end

  def walk(action, _context), do: action

  @doc """
  The ticks of the walk from `from` to where the character is now: the walk
  time of the place tree (`TalesForge.Turn.Rules.Travel`), else 1; nil when it did
  not walk.
  """
  @spec ticks(map(), String.t() | nil) :: non_neg_integer() | nil
  def ticks(world, from) do
    to = get_in(world, ["character", "location_id"])
    if is_binary(from) and from != to, do: Travel.ticks(world, from, to) || 1
  end
end
