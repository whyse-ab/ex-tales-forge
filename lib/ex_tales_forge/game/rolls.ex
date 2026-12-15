defmodule TalesForge.Game.Combat do
  @moduledoc """
  The opposed combat steps of stage 3 (`TalesForge.Game.Rolls`).
  The math is in `TalesForge.Game.Rules.Combat`.

    * `target/3` — before the roll: finds the person that the attack is aimed
      at. An unclear target blocks the action, and the turn asks the player.
    * `exchange/3` — after the roll: the player's d100 is the attack, and the
      defender may counterattack.
    * `book/2` — after the board: writes the defender's wounds to its
      character in the turn's cast (`board.cast`, a new minor foe joins
      it), writes the exchange to the outcome record and adds the
      `npc.down` or `npc.dead` event.

  NPC fighters and the character rules come from the `fighter` and
  `character_rules` adapters. The rolls come from `opts[:combat_rolls]` in
  tests, otherwise from `:rand`.
  """

  alias TalesForge.Characters
  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Game.Actions.ActionResult
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Rules.Combat
  alias TalesForge.Game.Turn.State

  defmodule Fight do
    @moduledoc """
    What `TalesForge.Game.Combat.exchange/3` returns: the `exchange`
    (or nil) and the minor `foe` fighter when the server made one.
    """
    defstruct [:exchange, :foe]

    @typedoc "An exchange and the minor foe the server made, if any."
    @type t :: %__MODULE__{
            exchange: map() | nil,
            foe: TalesForge.Characters.GameCharacter.t() | nil
          }
  end

  @doc """
  The target of a combat roll. Returns `{played, handler, target}`. For an
  unclear target, the handler is a rejected `narrate` handler that asks the
  player, the played action has no skill, and the target is
  `{:unclear, names}`. Without a combat roll, the target is nil.
  """
  @spec target(State.t(), PlayerAction.t(), ActionResult.t()) ::
          {PlayerAction.t(), ActionResult.t(), Combat.target() | nil}
  def target(turn, played, handler) do
    if combat_roll?(handler) do
      text = target_text(played, turn.raw_action)

      case Combat.target(played.action.target, text, {State.world_before(turn), turn.cast}) do
        {:unclear, names} -> {unrolled(played), ask(names), {:unclear, names}}
        found -> {played, handler, found}
      end
    else
      {played, handler, nil}
    end
  end

  # A target the player picked from the "whom?" question
  # (`Intent.Clarify.combat_target/3`) counts as named in the text.
  defp target_text(%PlayerAction{action: %{parameters: %{"target_chosen" => true}} = action}, raw)
       when is_binary(action.target),
       do: "#{raw} #{String.replace(action.target, "_", " ")}"

  defp target_text(_played, raw), do: raw

  defp combat_roll?(%{handler: "skill_check", skill: skill}), do: skill in Combat.combat_skills()

  defp combat_roll?(_handler), do: false

  @doc "The played action without its skill: a blocked action rolls nothing."
  @spec unrolled(PlayerAction.t()) :: PlayerAction.t()
  def unrolled(%PlayerAction{action: action} = played) do
    parameters = Map.delete(action.parameters || %{}, "skill")
    %PlayerAction{played | action: %{action | parameters: parameters}}
  end

  defp ask(names) do
    people = if names == [], do: "nobody", else: Enum.join(names, ", ")

    %ActionResult{
      handler: "narrate",
      notes: "Combat: the target is unclear. Ask the player whom the character attacks.",
      state_hints: %{
        "combat_target_unclear" => true,
        "rejected" => true,
        "reason" => "The target of the attack is unclear. The people here: #{people}."
      }
    }
  end

  @doc """
  The exchange for `target`, with the player's d100 from `mechanical`, in
  a `Fight`. Its `foe` is the minor foe fighter when the server made one.
  For an unclear target the exchange is `%{"target_unclear" => names}`; it
  is nil without a target or a roll.
  """
  @spec exchange(State.t(), Combat.target() | nil, map()) :: Fight.t()
  def exchange(_turn, {:unclear, names}, _mechanical),
    do: %Fight{exchange: %{"target_unclear" => names}}

  def exchange(_turn, nil, _mechanical), do: %Fight{}
  def exchange(_turn, _target, %{roll: nil}), do: %Fight{}

  def exchange(turn, target, mechanical) do
    {defender, foe} = defender(turn, target)
    character = Map.get(State.world_before(turn), "character", %{})

    # The attacker is the character as it is, with its own id (10c-c).
    player =
      character
      |> Map.put("name", character["name"] || "the character")
      |> GameCharacter.from_sheet()

    %Fight{
      exchange: Combat.exchange({player, defender}, mechanical.skill, rolls(turn, mechanical)),
      foe: foe
    }
  end

  # A minor foe of the cast fights as it is. Another person fights with the
  # fighter profile and the wounds of its character.
  defp defender(turn, {:npc, id}) do
    case turn.cast[id] do
      %GameCharacter{minor: true} = foe -> {foe, nil}
      member -> fighter(turn, id, member)
    end
  end

  defp defender(turn, {:foe, id, name}), do: new_foe(turn, id, name)

  defp fighter(turn, id, member) do
    case turn.adapters.fighter.(turn.session.id, id) do
      nil ->
        new_foe(turn, id, (member && member.name) || id)

      profile ->
        {profile |> Map.merge(wounds(member)) |> GameCharacter.from_sheet(), nil}
    end
  end

  defp wounds(%GameCharacter{} = member),
    do: member |> GameCharacter.to_sheet() |> Map.take(~w(wounds vitality))

  defp wounds(nil), do: %{}

  defp new_foe(turn, id, name) do
    rules = turn.adapters.character_rules.(State.world_before(turn)["adventure_id"])
    foe = Combat.minor_foe({id, name}, rules, Characters.seed_defaults(turn.session.id, id))
    {foe, foe}
  end

  defp rolls(turn, mechanical) do
    forced = qa_rolls(turn)
    injected = turn.opts |> Keyword.get(:combat_rolls, %{}) |> Map.merge(forced)

    %{
      attack: Map.get(injected, :attack, mechanical.roll),
      counter_chance: Map.get_lazy(injected, :counter_chance, &:rand.uniform/0),
      counter: Map.get_lazy(injected, :counter, fn -> :rand.uniform(100) end),
      death: Map.get_lazy(injected, :death, fn -> :rand.uniform(100) end),
      qa_forced: forced != %{}
    }
  end

  @doc """
  The forced combat rolls for QA, playtest only (QA 2026-10-15: Gentry could
  not test critical hits and misses). An admin sets them in the session's
  world_state JSON (admin, session page):

      "qa_rolls": {"attack": 1, "death": 100}

  `attack` is the player's attack d100 (1 is a critical hit when the attack
  target is above 10; 100 is a critical miss), `death` the death roll on a
  downed defender. Each value must be 1 to 100. They stay until the admin
  removes them. On any other role than playtest they do nothing.
  """
  @spec qa_rolls(State.t()) :: %{optional(:attack | :death) => 1..100}
  def qa_rolls(%State{role: :playtest} = turn) do
    case Map.get(State.world_before(turn), "qa_rolls") do
      %{} = rolls ->
        for {key, atom} <- [{"attack", :attack}, {"death", :death}],
            value = rolls[key],
            is_integer(value) and value in 1..100,
            into: %{},
            do: {atom, value}

      _ ->
        %{}
    end
  end

  def qa_rolls(_turn), do: %{}

  @doc """
  Books the fight on the board: writes the defender's wounds to its
  character in `board.cast` (a new minor foe joins the cast), puts the
  exchange in the outcome record (`"combat"`) and adds the events.
  """
  @spec book(map(), Fight.t()) :: map()
  def book(board, %Fight{exchange: %{"attack" => _} = exchange, foe: foe}) do
    {cast, events} = Combat.book(board.cast, board.world, {exchange, foe})
    world = Map.put(board.world, "combat_last", last(board.world, exchange))

    %{board | world: world, events: board.events ++ events}
    |> Map.put(:cast, cast)
    |> Map.put(:outcome, with_combat(Map.get(board, :outcome), exchange))
  end

  def book(board, %Fight{exchange: exchange}),
    do: Map.put(board, :outcome, with_combat(Map.get(board, :outcome), exchange))

  defp with_combat(record, exchange) when is_map(record) and is_map(exchange),
    do: Map.put(record, "combat", exchange)

  defp with_combat(record, _exchange), do: record

  # The play page shows the last exchange (QA 2026-10-14 08:57, #270).
  defp last(world, exchange) do
    %{
      "tick" => world["world_tick"],
      "location_id" => world["location_id"],
      "text" => Combat.summary(exchange)
    }
  end
end

defmodule TalesForge.Game.Rolls do
  @moduledoc """
  Stage 3 of a turn: the handler, the server mechanics and the board
  (inventory, clock, move, events, WorldSim, perception), then the world
  agents and the server prices (`WORLD_AGENTS=on`). Everything here is decided
  before the narration.

  Writes `outcome`: `handler`, `mechanical`, `board`, `agents` and
  `price_lines`, and `combat` (the exchange). A turn that the premise check
  refused halts before this stage (`TalesForge.Game.Checks.PremiseCheck.Step`)
  and gets the outcome of `unchanged/2` instead.
  The other blocks here are data: the handler is a `narrate` handler
  with `"rejected" => true` and the reason. The board carries the turn's
  cast (`board.cast`, `TalesForge.Characters.Cast`), with the fight booked on it.
  """

  require Logger

  alias TalesForge.AI.Calls.Steps
  alias TalesForge.Game.Actions.ActionResult
  alias TalesForge.Game.Actions.MechanicalResolution
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Apply
  alias TalesForge.Game.Checks.SelfCheck.Step, as: TurnSelfCheck
  alias TalesForge.Game.Combat, as: TurnCombat
  alias TalesForge.Game.Ledger
  alias TalesForge.Game.OutcomeRecord
  alias TalesForge.Game.Resolution
  alias TalesForge.Game.Rules.Actions
  alias TalesForge.Game.Rules.Combat
  alias TalesForge.Game.Rules.Rest
  alias TalesForge.Game.Rules.SkillSplit
  alias TalesForge.Game.Rules.TargetCheck
  alias TalesForge.Game.Rules.TurnRules
  alias TalesForge.Game.Turn.State
  alias TalesForge.World, as: WorldAgents

  @doc "Writes `outcome`."
  @spec apply(State.t()) :: State.t()
  def apply(%State{} = turn) do
    # JEV_SELF_CHECK=on: a speak to an NPC the text does not name, which
    # only asks, has no target from here on (the GM's action, the board).
    turn = TurnSelfCheck.address(turn)

    {handler, mechanical, ruled, played, combat} =
      Steps.time(:rules, fn -> rules(turn) end)

    booked = ruled.turn

    agents = agents(turn, ruled)
    {price_lines, board, priced} = prices(booked, agents, ruled)

    %{
      priced
      | outcome: %{
          handler: handler,
          mechanical: mechanical,
          board: board,
          agents: agents,
          price_lines: price_lines,
          played: played,
          combat: combat
        }
    }
  end

  @doc """
  The first describe step (`TalesForge.Game.Turn`): a refused conn skipped
  `apply/1`, so it gets the "no roll, no change" outcome of `unchanged/2`.
  Any other conn goes through as it is.
  """
  @spec refused(State.t()) :: State.t()
  def refused(%State{halted: {:refused, reason}} = turn),
    do: %{turn | outcome: unchanged(turn, reason)}

  def refused(%State{} = turn), do: turn

  @doc """
  The outcome of a refused turn: no roll, no change. The world stays as it
  was, there are no events, and the outcome record shows the action as
  rejected with `reason`.
  """
  @spec unchanged(State.t(), String.t()) :: map()
  def unchanged(%State{} = turn, reason) do
    world = State.world_before(turn)

    handler = %ActionResult{
      handler: "narrate",
      notes: "Premise check: the action is blocked.",
      state_hints: %{"reason" => reason}
    }

    record =
      OutcomeRecord.build(%OutcomeRecord.Input{
        world_before: world,
        world_after: world,
        action: turn.intent.action,
        handler: handler,
        inventory_result: {:error, "Premise check: " <> reason}
      })

    %{
      handler: handler,
      mechanical: %MechanicalResolution{outcome: "none", notes: "No skill check required."},
      board: %{
        world: world,
        cast: turn.cast,
        events: [],
        sim: %{fronts: [], people: []},
        outcome: record
      },
      agents: [],
      price_lines: []
    }
  end

  # The options of the board step (`TalesForge.Game.Resolution`).
  defp board_opts(turn, combat) do
    [
      catalogue_v2: State.flag?(turn, :jev_catalogue_v2),
      combat: combat
    ]
  end

  defp rules(%State{intent: player_action} = turn) do
    {targeted, ruled, target} = ruled(turn)
    apply? = State.flag?(turn, :turn_apply_outcomes)

    # TURN_APPLY_OUTCOMES=on: the board books the played action (with the
    # payment amount). Off: the board gets the action of the intent step.
    board_action = if apply?, do: targeted, else: player_action

    {character, rolled} = roll(turn, targeted, ruled)
    fight = TurnCombat.exchange(turn, target, rolled)
    board = board(turn, {character, ruled, board_action, rolled}, fight)

    # TURN_APPLY_OUTCOMES=on: the GM gets the handler after the board, for
    # example the short sleep after a failed room payment. Off: the handler
    # before it. Both with the board's decision on a buy or a sale.
    # JEV_SELF_CHECK=on: the GM's self-check facts, from after the trade.
    handler =
      if(apply?, do: board.handler, else: ruled)
      |> Resolution.trade_outcome(board.handler)
      |> TurnSelfCheck.hint(turn, board.world)

    mechanical =
      %{rolled | improvements: board.improvements, training: board.training}
      |> with_exchange(fight.exchange)

    {handler, mechanical, board, board_action, fight.exchange}
  end

  # The rules before the roll: the action handler, rest, the outcomes, the
  # place, the target and the lodging. Returns the played action, the
  # handler and the combat target.
  defp ruled(%State{intent: player_action} = turn) do
    world = State.world_before(turn)

    handler =
      player_action
      |> Actions.resolve()
      |> Rest.apply(world, player_action.overall_intent)

    {played, premised} =
      {handler, player_action}
      |> apply_outcomes({world, turn.cast}, State.flag?(turn, :turn_apply_outcomes))
      |> same_place(world, turn.raw_action)
      |> target_block({world, turn.cast}, turn.raw_action)

    ruled_before_target =
      premised
      |> lodging_rules(turn, played)
      |> injection_block(turn.injected)
      |> TurnSelfCheck.only_ask(turn)

    # The attack needs a person in the scene. An unclear target blocks the
    # roll, and the turn asks the player.
    TurnCombat.target(turn, played, ruled_before_target)
  end

  # The board after the roll, with the turn's cast and the fight booked on it,
  # and the turn with the ledger facts the board booked.
  defp board(turn, {character, ruled, board_action, rolled}, fight) do
    board =
      %Resolution{
        session: turn.session,
        character: character,
        handler: ruled,
        player_action: board_action,
        mechanical: rolled,
        opts: board_opts(turn, fight.exchange)
      }
      |> Resolution.resolve(turn)

    board
    |> Map.put(:cast, turn.cast)
    |> TurnCombat.book(fight)
    |> Map.put(:turn, board.turn)
  end

  # QA 2026-10-14 08:57, #270: the mechanical resolution
  # shows the exchange (the d100 against the Parry and the counterattack), and
  # the outcome is the hit or the miss of the attack, not the flat skill roll.
  defp with_exchange(mechanical, %{"attack" => attack} = exchange) do
    %{
      mechanical
      | combat: exchange,
        outcome: attack_outcome(attack),
        notes: Combat.summary(exchange)
    }
  end

  defp with_exchange(mechanical, _exchange), do: mechanical

  # QA 2026-10-14 21:15: the outcome keeps the d100 band of the attack
  # (critical success, near miss, critical failure), not only hit or miss.
  defp attack_outcome(%{"result" => result}) when is_binary(result), do: result
  defp attack_outcome(%{"hit" => true}), do: "success"
  defp attack_outcome(_attack), do: "failure"

  # SKILL_SPLIT=on: the split request of the player rolls each part
  # (TalesForge.Game.Rules.SkillSplit). Off: one roll, as before.
  defp roll(turn, played, ruled) do
    if State.flag?(turn, :skill_split) do
      world = turn.session.world_state || %{}

      SkillSplit.apply(
        Map.get(world, "character", %{}),
        %SkillSplit.Check{
          player_action: played,
          handler: ruled,
          text: turn.raw_action,
          rolls: Keyword.get(turn.opts, :rolls, [])
        }
      )
    else
      Resolution.apply_mechanics(turn.session.world_state, played, ruled)
    end
  end

  # A move to the place where the character is plays no walk, with or
  # without TURN_APPLY_OUTCOMES (TalesForge.Game.Apply.same_place/3).
  defp same_place({played, handler}, world, text),
    do: {played, Apply.same_place(handler, world, text)}

  # A dead person, or a social check at a person who is elsewhere
  # (TalesForge.Game.Rules.TargetCheck): the action is blocked with the reason.
  defp target_block({played, %{state_hints: %{"rejected" => true}} = handler}, _scene, _text),
    do: {played, handler}

  defp target_block({played, handler}, scene, text) do
    case TargetCheck.reason(scene, played.action, text) do
      nil ->
        {played, handler}

      reason ->
        blocked = %ActionResult{
          handler: "narrate",
          notes: "Target check: the action is blocked.",
          state_hints: %{"target_rejected" => true, "rejected" => true, "reason" => reason}
        }

        {TurnCombat.unrolled(played), blocked}
    end
  end

  # TURN_STATE_FROM_MECHANICS=on (provisional rule): "pay for a room" with
  # nobody here who rents rooms is rejected (TalesForge.Game.Rules.TurnRules).
  defp lodging_block(%{state_hints: %{"rejected" => true}} = handler, _world, _action),
    do: handler

  defp lodging_block(handler, world, player_action) do
    if player_action.action.action_type == :spend and
         Rest.lodging_then_sleep?(player_action.overall_intent || "") and
         not TurnRules.lodging_seller?(world, world["location_id"]) do
      %ActionResult{
        handler: "narrate",
        notes: "Room payment: nobody here rents rooms.",
        state_hints: %{
          "lodging_rejected" => true,
          "rejected" => true,
          "reason" => TurnRules.nobody_rents_rooms()
        }
      }
    else
      handler
    end
  end

  # TURN_APPLY_OUTCOMES=on: a purchase of a service is a payment, a payment
  # gets its amount, and a talk that sets out for an unknown place keeps the
  # character here (TalesForge.Game.Apply). Moves are settled by the intent
  # step (TalesForge.World.destination/3).
  # Takes the {handler, action} pair. Returns {action, handler}.
  defp apply_outcomes({handler, played}, _scene, false), do: {played, handler}

  defp apply_outcomes({handler, played}, {world, cast} = scene, true) do
    {listed, item} = Apply.item_buy(played, handler, cast)

    {paid, priced} =
      listed |> Apply.put_lodging_payee(world, cast) |> Apply.put_spend_amount(item)

    moved =
      priced
      |> Apply.deferred_move(scene, played.overall_intent)
      |> Apply.wait_until(world, played.overall_intent)
      |> Apply.service_prices(world, played.overall_intent)

    {paid, moved}
  end

  # TURN_APPLY_OUTCOMES=on: "pay for a room and go to sleep" also plays the
  # sleep. A rejected payment gets the short sleep.
  defp sleep_after_lodging(handler, world, player_action),
    do: Apply.sleep_after_lodging(handler, world, player_action.overall_intent)

  # The room payment rules (lodging_block/3 and sleep_after_lodging/3), each
  # behind its flag.
  defp lodging_rules(handler, turn, played) do
    world = State.world_before(turn)
    apply? = State.flag?(turn, :turn_apply_outcomes)
    lodging? = apply? or State.flag?(turn, :turn_state_from_mechanics)

    handler
    |> when_on(lodging?, &lodging_block(&1, world, played))
    |> when_on(apply?, &sleep_after_lodging(&1, world, played))
  end

  # A rule step that only runs when its flag is on.
  defp when_on(handler, true, step), do: step.(handler)
  defp when_on(handler, false, _step), do: handler

  # HISTORY_STRIP_INJECTION=on: an injection turn plays no action.
  defp injection_block(handler, false), do: handler

  defp injection_block(_handler, true) do
    %ActionResult{
      handler: "narrate",
      notes: "Out-of-character text: the server plays no action. Decline in character.",
      state_hints: %{"no_action" => true}
    }
  end

  # Prototype, WORLD_AGENTS=on: the agents relevant to this turn and their facts.
  defp agents(turn, board) do
    if State.flag?(turn, :world_agents),
      do: Steps.time(:world_facts, fn -> WorldAgents.collect(turn.session.id, board.world) end),
      else: []
  end

  # A world price paid is booked on the turn as a spend (#921, #930); the
  # sheet reads the purse back from the rows the turn sees.
  defp pay(world, turn, 0), do: {world, turn}

  defp pay(world, turn, paid) do
    player = Ledger.Cast.player(turn.session.id)
    {_paid, turn} = State.book(turn, {:spend, player, paid, nil, "a price"})
    {Ledger.Cast.put_goods(world, State.rows(turn), player), turn}
  end

  defp prices(turn, [], board), do: {[], board, turn}

  defp prices(turn, agents, board) do
    Steps.time(:prices, fn ->
      {lines, paid} =
        WorldAgents.prices(agents, board.world, %{
          raw_action: turn.raw_action,
          player_action: turn.intent
        })

      if lines != [],
        do: Logger.info("world prices session=#{turn.session.id} lines=#{inspect(lines)}")

      {world, turn} = pay(board.world, turn, paid)
      {lines, %{board | world: world}, turn}
    end)
  end
end
