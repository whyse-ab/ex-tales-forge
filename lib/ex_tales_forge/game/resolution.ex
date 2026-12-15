defmodule TalesForge.Game.Resolution do
  @moduledoc """
  The board step of a turn and its input: the session, the
  character, the handler, the PlayerAction, the mechanical resolution and
  the options (`:combat`, `:improvement_rolls`, `:death_roll`, ...). Also the
  mechanics step before it (`apply_mechanics/3`).

  Goods and coin move only on the fact ledger (`TalesForge.Game.Ledger`,
  #920). A spend, a wage and a training fee are ledger writes. Another goods
  action that reaches the turn has no ledger command (haggling, a bundle, a
  named price): the engine refuses it, records a `ledger.refusal`, and
  nothing moves. Words that Jev reads as a ledger command never reach the
  turn (`TalesForge.Game.Sessions.submit_message/3`).

  `resolve/1` runs the step: PlayerAction → handler → server mechanics → goods on the fact
  ledger → clock+move →
  events → World.Tick → Perception → vitality → banked LP spent on improvement
  attempts on a long rest (`TalesForge.Game.Rules.Progression`) → premise check.
  The steps of `TalesForge.Game.Turn` call this module; it calls
  none of them.

  On a long rest the skills that improved overnight go to the per-turn GM
  prompt (`TalesForge.Game.Context.rest_growth_section/1`) so the GM can
  narrate the character waking surer of them.

  The board step writes an outcome record (`TalesForge.Game.OutcomeRecord`).
  The record goes to the turn as a `turn.outcome` event. With
  `TURN_OUTCOME_IN_PROMPT=on` it also goes to the per-turn GM prompt.
  """

  require Logger
  alias TalesForge.Characters

  alias TalesForge.Game.Events
  alias TalesForge.Game.OutcomeRecord
  alias TalesForge.Game.Rules.Actions
  alias TalesForge.Game.Rules.Arrivals
  alias TalesForge.Game.Rules.Mechanics
  alias TalesForge.Game.Rules.Progression
  alias TalesForge.Game.Rules.Reflection

  alias TalesForge.Game.Actions.ActionResult
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction

  alias TalesForge.Game.Apply
  alias TalesForge.Game.Resolution.Goods
  alias TalesForge.Game.Rules.Train
  alias TalesForge.Game.Rules.WalkThenTrade
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.World.Clock
  alias TalesForge.World.Crossroads
  alias TalesForge.World.Perception
  alias TalesForge.World.Tick

  @enforce_keys [:session, :handler, :player_action, :mechanical]
  defstruct [:session, :character, :handler, :player_action, :mechanical, :turn, opts: []]

  @type t :: %__MODULE__{
          session: TalesForge.Game.Schemas.GameSession.t(),
          character: map() | nil,
          handler: struct(),
          player_action: struct(),
          mechanical: struct(),
          turn: TalesForge.Game.Turn.State.t() | nil,
          opts: keyword()
        }

  @doc """
  The board step of the turn `turn`: `resolve/1` books the turn's ledger
  facts on `turn` (`State.book/2`) and gives the turn back as `:turn`.
  """
  @spec resolve(t(), TalesForge.Game.Turn.State.t()) :: map()
  def resolve(%__MODULE__{} = board, %TalesForge.Game.Turn.State{} = turn),
    do: resolve(%{board | turn: turn})

  @doc """
  The board step: trade, catalogue, clock and move, events, World.Tick,
  perception, reflection and learning points, then the outcome record.
  """
  @spec resolve(t()) :: map()
  def resolve(%__MODULE__{session: session} = board) do
    world_before = session.world_state || %{}
    {world_traded, inventory_result, board} = trade_step(world_before, board)
    {{world_paused, paused}, improvements, training} = pause_step(world_traded, board)

    %{world: world, handler: handler} =
      result =
      %{
        turn: paused.turn,
        world: world_paused,
        improvements: improvements,
        training: training,
        handler: board.handler
      }
      |> tick(paused, world_before)
      |> perceive(paused)

    outcome =
      OutcomeRecord.build(%OutcomeRecord.Input{
        world_before: world_before,
        world_after: world,
        action: board.player_action.action,
        handler: handler,
        inventory_result: inventory_result
      })

    Map.put(result, :outcome, outcome)
  end

  # Goods on the ledger, the catalogue and the premise of the goods. Gives
  # the world, the goods result and `board` with the handler marked rejected
  # or as an unpaid sleep.
  defp trade_step(world_before, %__MODULE__{handler: handler} = board) do
    world_walked =
      world_before
      |> put_in(["character"], board.character)
      |> walk_first(board)

    {world_goods, goods_result, booked} = Goods.goods(world_walked, board)
    {world_traded, traded, catalogued} = Goods.catalogue({world_goods, goods_result}, booked)

    inventory_result = premise_result(handler, traded)

    handler =
      handler
      |> mark_rejected(inventory_result)
      |> unpaid_sleep(inventory_result)
      |> decided_trade(inventory_result, board.player_action.action)

    {world_traded, inventory_result, %{catalogued | handler: handler}}
  end

  # A trade that walks first (`"move_to"`, `TalesForge.Game.Intent`): the
  # character is at the place, with who is there, before the trade.
  defp walk_first(
         world,
         %__MODULE__{player_action: %{action: %{parameters: %{"move_to" => to}}}} = board
       ),
       do: world |> move_to(to) |> apply_location_presence(board.session)

  defp walk_first(world, %__MODULE__{}), do: world

  # The move, who is present, then the pause or the training.
  defp pause_step(world_traded, %__MODULE__{opts: opts} = board) do
    moved_from = board.character["location_id"]

    world_traded
    |> maybe_move(board.handler)
    |> apply_location_presence(board.session)
    |> apply_pause_or_train(%{board | opts: Keyword.put(opts, :moved_from, moved_from)})
  end

  # The turn's events and one world-sim tick.
  defp tick(%{world: world_paused} = result, %__MODULE__{} = board, world_before) do
    {events, sim} =
      simulate_world(
        %Events.Turn{
          player_action: board.player_action,
          handler: board.handler,
          mechanical: board.mechanical,
          world_before: world_before,
          world_after: world_paused
        },
        board.session.id
      )

    Map.merge(result, %{events: events, sim: sim})
  end

  # What the character perceives after the tick, vitality, reflection and
  # the banked LP spent on a long rest.
  defp perceive(%{world: world_paused, events: events, sim: sim} = result, %__MODULE__{} = board) do
    %__MODULE__{handler: handler, player_action: player_action, opts: opts} = board

    {world, spent, needs_reflection} =
      world_paused
      |> perceived(events, sim)
      |> Mechanics.apply_vitality(board.mechanical, opts)
      |> note_reflection(player_action, result.improvements)
      |> maybe_spend_lp(handler, opts)

    Map.merge(result, %{
      world: world,
      improvements: result.improvements ++ spent,
      needs_reflection: needs_reflection,
      turn_growth: if(long_rest?(handler), do: [], else: spent)
    })
  end

  # The world as the character perceives it after the tick: who the fronts
  # moved in, no situation line about a hidden event, the public facts.
  defp perceived(world, events, sim) do
    hidden = Enum.reject(events, & &1["player_aware"])

    world
    |> Arrivals.present(sim.people)
    |> Perception.scrub_situation_lines(hidden)
    |> Perception.snapshot_public_facts(sim.fronts ++ sim.people)
    |> Arrivals.put(sim)
  end

  # The turn's events with the session's fronts and people, then one
  # world-sim tick of them.
  defp simulate_world(%Events.Turn{} = turn, session_id) do
    fronts = TalesForge.World.sim_fronts(session_id)
    people = Characters.sim_people(session_id)
    events = Events.from_turn(%{turn | fronts: fronts, people: people})
    {:ok, sim} = Tick.tick(%{fronts: fronts, people: people, events: events})
    Arrivals.after_tick({events, sim}, people, turn.world_after)
  end

  defp apply_pause_or_train(world, %__MODULE__{handler: %{handler: "train"}} = board),
    do: apply_training(world, board)

  defp apply_pause_or_train(world, %__MODULE__{handler: handler, opts: opts} = board),
    do: {{Clock.advance(world, ticks(world, handler, opts[:moved_from])), board}, [], nil}

  # Hierarchical locations (board card 7aba0394, PR 2): a move costs the walk
  # time from the place tree (TalesForge.Game.Rules.Travel), when the places have
  # positions. Other actions, and a rejected move, keep their cost.
  # A trade that walked first (TalesForge.Game.Rules.WalkThenTrade) costs the walk,
  # then the trade.
  defp ticks(world, handler, from) do
    delta = Actions.tick_delta(handler)

    case {handler.handler, WalkThenTrade.ticks(world, from)} do
      {_, nil} -> delta
      {"move", walk} when delta == 1 -> walk
      {_, walk} -> delta + walk
    end
  end

  # Decisions 2026-10-09: banked LP (one per failure) are
  # resolved only on a long rest (sleep, or a wait of six hours or more): at
  # most +1 per skill, and the skill's LP are gone afterwards, except for a
  # skill at the reflection level the character did not reflect on, whose LP
  # stay banked (Progression.resolve_rest/3). The "reflecting" list is cleared
  # by the rest, and so is "improved_since_rest". The physical skills in
  # Progression.immediate_skills/0 are resolved at the end of any other turn
  # (Progression.resolve_turn/3, at most +1 per skill per long-rest cycle).
  # The dead learn nothing.
  defp maybe_spend_lp(world, handler, opts) do
    if Mechanics.dead?(world) do
      {world, [], []}
    else
      character = Map.get(world, "character", %{})
      rolls = opts[:improvement_rolls] || %{}
      reflected = Map.get(character, "reflecting", [])

      if long_rest?(handler) do
        {rested, attempts, needs} =
          Progression.resolve_rest(character, rolls, reflected: reflected)

        rested = Map.drop(rested, ["reflecting", "improved_since_rest"])
        {put_in(world, ["character"], rested), attempts, needs}
      else
        {now, attempts} = Progression.resolve_turn(character, rolls, reflected: reflected)
        {put_in(world, ["character"], now), attempts, []}
      end
    end
  end

  # Skills the player's words reflect on, practise or study
  # (TalesForge.Game.Rules.Reflection), and a skill trained with a trainer this turn,
  # are kept in the character's "reflecting" list until the next long rest. The
  # key is only written when there is something to keep.
  defp note_reflection(world, player_action, turn_attempts) do
    trained = for %{"bonus" => _, "skill" => skill} <- turn_attempts, do: skill
    found = Reflection.skills(player_action.overall_intent) ++ trained

    if found == [], do: world, else: update_in(world, ["character"], &add_reflecting(&1, found))
  end

  defp add_reflecting(character, skills) do
    character = character || %{}
    already = Map.get(character, "reflecting", [])
    Map.put(character, "reflecting", Enum.sort(Enum.uniq(already ++ skills)))
  end

  defp long_rest?(%{state_hints: %{"sleep_ticks" => _}} = handler),
    do: handler |> Actions.tick_delta() |> Progression.long_rest?()

  defp long_rest?(%{handler: "wait"} = handler),
    do: handler |> Actions.tick_delta() |> Progression.long_rest?()

  defp long_rest?(_handler), do: false

  defp apply_training(
         world,
         %__MODULE__{
           session: session,
           player_action: player_action,
           opts: opts
         } = board
       ) do
    action = player_action.action
    npc_id = action.target
    present_ids = Map.get(world, "present_npcs", [])
    npc_def = trainer_personality(session.id, npc_id)
    character = Map.get(world, "character", %{})

    {taught, improvements, training, ticks} =
      Train.apply(
        %Train.Session{character: character, trainer: npc_def, present_ids: present_ids},
        action,
        opts
      )

    world =
      world
      |> put_in(["character"], taught)
      |> Clock.advance(ticks)
      |> Goods.pay_fees(improvements, board)

    {paid_world, paid_board} = world
    {{paid_world, paid_board}, improvements, training}
  end

  defp trainer_personality(session_id, npc_id) when is_binary(npc_id) and npc_id != "" do
    case Characters.get(session_id, npc_id) do
      %{personality: personality} when is_map(personality) -> personality
      _ -> %{}
    end
  end

  defp trainer_personality(_session_id, _npc_id), do: %{}

  @doc false
  @spec apply_mechanics(map() | nil, PlayerAction.t(), ActionResult.t()) :: {map(), struct()}
  def apply_mechanics(world_state, player_action, handler) do
    character = Map.get(world_state || %{}, "character", %{})
    Mechanics.apply_server_mechanics(character, player_action, handler)
  end

  defp apply_location_presence(world_state, %GameSession{} = session) do
    location_id = get_in(world_state, ["character", "location_id"])
    location = Crossroads.runtime_location(world_state, location_id)

    world_state
    |> Map.put("location_id", location_id)
    |> Map.put(
      "location_name",
      Map.get(location, "name", Map.get(world_state, "location_name"))
    )
    |> Map.put("present_npcs", Characters.sync_present(session.id, location_id))
  end

  defp maybe_move(world_state, %{handler: "move", state_hints: %{"location_id" => location_id}})
       when is_binary(location_id) do
    move_to(world_state, location_id)
  end

  defp maybe_move(world_state, %{handler: "move", target: target}) when is_binary(target) do
    move_to(world_state, target)
  end

  defp maybe_move(world_state, _), do: world_state

  # Only to a place that exists (the intent step resolves names and routes;
  # this guards a stale or invented id).
  defp move_to(world_state, location_id) do
    if Crossroads.runtime_location(world_state, location_id) != %{} do
      put_in(world_state, ["character", "location_id"], location_id)
    else
      Logger.warning("move ignored: unknown location_id=#{inspect(location_id)}")
      world_state
    end
  end

  defp premise_result(%{state_hints: %{"lodging_rejected" => true, "reason" => reason}}, _result),
    do: {:error, reason}

  defp premise_result(_handler, result), do: result

  # Stage 3 rejected the action, so the turn costs no game time
  # (Actions.tick_delta/1).
  defp mark_rejected(handler, {:error, _reason}),
    do: %{handler | state_hints: Map.put(handler.state_hints || %{}, "rejected", true)}

  defp mark_rejected(handler, _result), do: handler

  # A buy or a sale as the board step decided it, for the GM
  # (`trade_outcome/2`): done, or refused with nothing moved.
  defp decided_trade(handler, result, %SingleAction{action_type: type})
       when type in [:buy, :sell] do
    case trade_status(result) do
      nil -> handler
      {status, detail} -> put_trade(handler, %{"status" => status, "detail" => detail})
    end
  end

  defp decided_trade(handler, _result, _action), do: handler

  defp trade_status({:error, reason}), do: {"refused", reason}
  defp trade_status({:ok, %{applied: [done | _]}}), do: {"done", done}
  defp trade_status(_result), do: nil

  defp put_trade(handler, trade),
    do: %{handler | state_hints: Map.put(handler.state_hints || %{}, "trade", trade)}

  @doc """
  `handler` (what the GM gets) with the board step's decision on the buy or
  the sale of `board_handler` (`"trade"`), and for a refusal its reason as
  the handler's `"reason"` (the GM turn section of the prompt). The GM
  narrates only that outcome. Gentry's playtest sessions 643b8031 (a sale
  that paid nothing narrated as paid) and 3d9788e0 (a sale the server made
  narrated as refused), 2026-10-18.

      iex> refused = %TalesForge.Game.Actions.ActionResult{handler: "inventory",
      ...>   state_hints: %{"trade" => %{"status" => "refused", "detail" => "No price for travel cloak: nothing changed hands."}}}
      iex> TalesForge.Game.Resolution.trade_outcome(%TalesForge.Game.Actions.ActionResult{handler: "inventory"}, refused).state_hints["reason"]
      "No price for travel cloak: nothing changed hands."
  """
  @spec trade_outcome(ActionResult.t(), ActionResult.t()) :: ActionResult.t()
  def trade_outcome(%ActionResult{} = handler, %ActionResult{
        state_hints: %{"trade" => %{"status" => "refused", "detail" => reason} = trade}
      }),
      do: %{
        handler
        | state_hints:
            Map.merge(handler.state_hints || %{}, %{"trade" => trade, "reason" => reason})
      }

  def trade_outcome(%ActionResult{} = handler, %ActionResult{state_hints: %{"trade" => trade}}),
    do: put_trade(handler, trade)

  def trade_outcome(handler, _board_handler), do: handler

  # A failed room payment gives the short sleep, with no paid bed.
  defp unpaid_sleep(handler, {:error, _reason}), do: Apply.unpaid_sleep(handler)

  defp unpaid_sleep(handler, _result), do: handler
end
