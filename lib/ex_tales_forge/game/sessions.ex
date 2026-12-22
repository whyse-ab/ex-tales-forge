defmodule TalesForge.Game.Sessions.Request do
  @moduledoc """
  One player message on its way from `TalesForge.Game.Sessions.submit_message/3`
  to the turn job: the session, the player's words, the submit options
  (`:option_id`, `:clarification_id`, `:founder`, ...) and the intent context
  once it is built.
  """

  @enforce_keys [:session, :raw_action, :opts]
  defstruct [:session, :raw_action, :opts, context: nil]

  @type t :: %__MODULE__{
          session: TalesForge.Game.Schemas.GameSession.t(),
          raw_action: String.t(),
          opts: keyword(),
          context: map() | nil
        }
end

defmodule TalesForge.Game.Sessions do
  @moduledoc """
  Coordinates database sessions, the intent step, and Tier 2 Oban jobs.

  A core game runtime module: Ecto schemas (TalesForge.Schemas.*) and Repo only.
  """

  import Ecto.Query

  require Logger

  alias TalesForge.Characters

  alias TalesForge.AI.Calls.{Steps, Tags}
  alias TalesForge.AI.Jev
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.CoinLine
  alias TalesForge.Game.Context
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Processor.Scene
  alias TalesForge.Game.Records
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Rules.Mechanics
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions.PubSub, as: SessionPubSub
  alias TalesForge.Game.Sessions.Request
  alias TalesForge.Ops.Config
  alias TalesForge.Repo
  alias TalesForge.Workers.{ProcessScene, ProcessTurn}
  alias TalesForge.World.Adventures
  alias TalesForge.World.Crossroads
  alias TalesForge.World.Features
  alias TalesForge.World.Pack

  def list_sessions do
    GameSession
    |> order_by([s], desc: s.inserted_at)
    |> Repo.all()
  end

  @doc """
  The session with its player character in `world_state["character"]`, read
  from the character's row (`TalesForge.Characters.put_sheets/1`), with its
  inventory and coins from the chronicle (`TalesForge.Game.Chronicle.Cast.put_goods/1`).
  """
  @spec get_session!(Ecto.UUID.t()) :: GameSession.t()
  def get_session!(id),
    do: GameSession |> Repo.get!(id) |> Characters.put_sheets() |> Chronicle.Cast.put_goods()

  defp get_session(id) do
    case Repo.get(GameSession, id) do
      nil -> {:error, :not_found}
      session -> {:ok, session |> Characters.put_sheets() |> Chronicle.Cast.put_goods()}
    end
  end

  @character_opts [:controller, :controller_ref, :owner_player_id, :character]

  @doc """
  Creates a session with its world, NPCs, fronts and characters.

  Besides the session fields, `attrs` takes `:adventure_id` and the player
  character options `:controller` (`"player"` or `"bot"`), `:controller_ref`
  and `:owner_player_id` (see `TalesForge.Characters.seed_session/2`).

  `:character` is a created player character in the shape of a pack character
  file (`TalesForge.Characters.Creation.finalize/1`). It replaces the pack's
  default character (Elara) in `world_state["character"]` and gives the
  `characters` row its levers. An invalid one returns
  `{:error, {:invalid_character, message}}` and creates nothing.

  A session carries no Jev setting: `INTENT_JEV` is one global switch read on
  every turn (`TalesForge.AI.Jev`).
  """
  def create_session(attrs \\ %{}) do
    adventure_id = adventure_id_from(attrs)

    character_opts =
      Map.take(attrs, @character_opts ++ Enum.map(@character_opts, &Atom.to_string/1))

    with {:ok, character} <- validate_character(character_opts),
         world =
           adventure_id
           |> materialize_world()
           |> Map.put("game_system", TalesForge.Game.Rules.DiceSystem.default())
           |> put_character(character) do
      insert_session(attrs, world, character_opts)
    end
  end

  defp insert_session(attrs, world, character_opts) do
    with {:ok, session} <-
           %GameSession{}
           |> GameSession.changeset(session_attrs(attrs, world, character_opts))
           |> Repo.insert(),
         {:ok, session} <- Characters.seed_session(session, character_opts),
         _started = Chronicle.run(session.id, :start),
         {:ok, _} <- ensure_scene(session) do
      {:ok, Repo.preload(session, [:front_instances])}
    end
  end

  defp session_attrs(attrs, world, character_opts) do
    %{
      name: Adventures.title(adventure_id_from(attrs)),
      status: "active",
      world_state: world
    }
    |> Map.merge(Map.drop(attrs, [:adventure_id, "adventure_id"] ++ Map.keys(character_opts)))
    |> Map.put(:world_state, world)
  end

  defp validate_character(opts) do
    case Map.get(opts, :character) || Map.get(opts, "character") do
      nil ->
        {:ok, nil}

      character when is_map(character) ->
        {:ok, Pack.validate_player_character!(character, "created character")}

      other ->
        {:error, {:invalid_character, "expected a map, got #{inspect(other)}"}}
    end
  rescue
    e in ArgumentError -> {:error, {:invalid_character, Exception.message(e)}}
  end

  defp put_character(world, nil), do: world

  defp put_character(world, character) do
    sheet =
      character
      |> Pack.sheet()
      |> Map.delete("creation")
      |> Map.put("location_id", world["location_id"])

    Map.put(world, "character", sheet)
  end

  defp adventure_id_from(attrs) do
    Map.get(attrs, :adventure_id) || Map.get(attrs, "adventure_id") || "crossroads_ledger"
  end

  # Dual path: complete packs fail-fast via Pack; Crossroads keeps today's seed.
  # The session's world features (`Features.for_new_session/0`) are chosen here,
  # once, and stored in world_state["features"].
  defp materialize_world("tin_valley"),
    do: Pack.materialize("tin_valley", Features.for_new_session())

  defp materialize_world(_adventure_id), do: Crossroads.default_world_state()

  def scene_status(session_id) do
    session_id
    |> get_session!()
    |> Scene.scene_status()
  end

  def ensure_scene(%GameSession{} = session) do
    if Scene.needs_scene?(session.world_state) do
      enqueue_scene(session.id)
    else
      {:ok, :scene_ready}
    end
  end

  def ensure_scene(session_id) when is_binary(session_id) do
    session_id
    |> get_session!()
    |> ensure_scene()
  end

  @doc """
  Submits the player's `text` for the session's next turn: reads the intent,
  then enqueues the turn job or, when the read is unsure, stores and
  broadcasts a clarification question (`{:ok, %{status: :clarification}}`).

  `opts` answers a pending clarification: `:clarification_id` with
  `:option_id` picks one of its options, and `:clarification_id` with text
  answers it in words. A picked option needs no text: blank `text` plays the
  player's words from when the question was asked (the play page sends none,
  so whatever sits in the input box doesn't matter). A clarification that is
  no longer pending returns `{:error, :clarification_expired}`. Blank text
  without an option returns `{:error, :empty_message}`.

  `:founder` is the email of the signed-in founder who plays. The turn row
  stores it for the work log.

  First, Jev reads the words against the commands of the chronicle
  (`TalesForge.Game.Chronicle.Talk.player/3`, #920). Words that Jev reads as a
  command (a buy, a sale, a gift, "Yes." to an open offer) resolve on the
  chronicle and return `{:ok, %{status: :chronicle, said: said}}` with the facts
  and the narration. A slash command with a missing or unclear argument
  (`/sell`) returns the same shape, with the clarifying question as the
  prose and no turn. Other words play the turn. An answer to a
  clarification always plays the turn.
  """
  @spec submit_message(String.t(), String.t(), keyword()) ::
          {:ok,
           %{
             required(:status) => :processing | :clarification | :chronicle,
             optional(atom()) => term()
           }}
          | {:error, term()}
  def submit_message(session_id, text, opts \\ []) when is_binary(text) do
    trimmed = String.trim(text)

    if trimmed == "" and not option_pick?(opts) do
      {:error, :empty_message}
    else
      with {:ok, session} <- get_session(session_id),
           :ok <- reject_if_dead_or_busy(session),
           {:ok, action_text} <- action_text(session, trimmed, opts),
           {:turn, played, turn_opts} <- ready_turn(session, action_text, opts) do
        resolve_and_enqueue(session, played, turn_opts)
      end
    end
  end

  @doc """
  The clarification question still waiting for the player's answer in
  `world_state`, or nil. The play page shows it again after a reload.
  """
  @spec pending_clarification(map() | nil) :: map() | nil
  def pending_clarification(%{"pending_clarification" => %{"clarification_id" => _} = pending}),
    do: pending

  def pending_clarification(_world_state), do: nil

  @doc "True when the session has a turn job that is not finished yet (#676)."
  @spec turn_unfinished?(String.t()) :: boolean()
  def turn_unfinished?(session_id) do
    Repo.exists?(
      from(j in Oban.Job,
        where: j.worker == "TalesForge.Workers.ProcessTurn",
        where: j.state in ~w(suspended scheduled available executing retryable),
        where: fragment("?->>'session_id'", j.args) == ^session_id
      )
    )
  end

  # A turn job of the session is not finished yet (#676): a reload or a second
  # tab starts no second turn. The submit counts as a turn in progress.
  defp reject_if_dead_or_busy(session) do
    with :ok <- reject_if_dead(session) do
      if turn_unfinished?(session.id), do: {:error, :turn_in_progress}, else: :ok
    end
  end

  defp option_pick?(opts), do: opts[:option_id] != nil and opts[:clarification_id] != nil

  defp ready_turn(session, text, opts) do
    with :play <- Chronicle.Hint.check(session.id, text, opts[:option_id]),
         :ok <- require_scene_ready(session),
         do: chronicle_command(session.id, text, opts)
  end

  # Words that Jev reads as a chronicle command play on the chronicle (#920);
  # else `{:turn, text, opts}`, the text the turn plays. A clarify reason (#937)
  # is a chronicle result too: the words start no turn. The NPC answers an `/ask`
  # (#899) and a `/say` (#964) in a turn that plays the command; free-text `/say`
  # keeps the player's own trimmed prose (#1141) and marks `said: true` in opts.
  defp chronicle_command(session_id, text, opts) do
    with nil <- opts[:clarification_id],
         actor when is_binary(actor) <- Chronicle.Cast.player(session_id),
         %{command: %Command{} = command} = said <-
           Talk.player(session_id, actor, text) do
      case said.outcome do
        {:said, _args} ->
          {:turn, Command.turn_line(Chronicle.load(session_id), command, text),
           Keyword.put(opts, :said, true)}

        {:ask, _args} ->
          {:turn, Command.turn_line(Chronicle.load(session_id), command, text),
           Keyword.put(opts, :ask, %{"person" => command.who, "hook" => command.about})}

        _chronicle ->
          {:ok, %{status: :chronicle, said: said}}
      end
    else
      _turn -> {:turn, text, opts}
    end
  end

  # The text the turn plays. A picked option with no text of its own plays the
  # player's words from when the question was asked; any other answer to a
  # clarification needs that clarification to still be pending.
  defp action_text(session, text, opts) do
    case {opts[:clarification_id], pending_clarification(session.world_state)} do
      {nil, _pending} -> {:ok, text}
      {id, %{"clarification_id" => id} = pending} when text == "" -> pending_text(pending)
      {id, %{"clarification_id" => id}} -> {:ok, text}
      _expired -> {:error, :clarification_expired}
    end
  end

  defp pending_text(pending) do
    case String.trim(pending["player_text"] || pending["raw_action"] || "") do
      "" -> {:error, :empty_message}
      text -> {:ok, text}
    end
  end

  @doc """
  What the play page shows as the story so far: scenes, turns and stored
  chronicle-only entries (`TalesForge.Game.Chronicle.Story`), merged by
  `inserted_at`. Needs `:turns` and `:scenes` preloaded.
  """
  def transcript(%GameSession{} = session) do
    outcomes = Records.outcomes(session.id)
    Chronicle.Story.transcript(session, &gm_entry(&1, outcomes[&1.turn_number]))
  end

  @doc "The story entry of a turn's GM narrative (`entries-<turn_id>-gm` on the page)."
  @spec gm_entry(TalesForge.Game.Schemas.Turn.t()) :: map()
  def gm_entry(turn) do
    gm_entry(turn, Records.outcomes(turn.game_session_id)[turn.turn_number])
  end

  # `record` is the turn's outcome record, or nil.
  defp gm_entry(turn, record) do
    %{
      id: "#{turn.id}-gm",
      role: "gm",
      text: turn.narrative || "",
      roll: TalesForge.Game.Rules.RollLine.text(turn.mechanical_resolution),
      coins: CoinLine.text(record)
    }
  end

  defp resolve_and_enqueue(%GameSession{} = session, raw_action, opts) do
    req = %Request{session: session, raw_action: raw_action, opts: opts}

    case Config.intent_jev_mode() do
      :on -> resolve_and_enqueue_jev(req)
      :off -> resolve_and_enqueue_switch_off(req)
    end
  end

  # INTENT_JEV=off, the global kill switch: the Elixir reader (the heuristic and
  # the Tier 1 LLM) reads every turn and no Jev call is made.
  defp resolve_and_enqueue_switch_off(%Request{session: session} = req) do
    req = %{req | context: Context.build_intent_context(session)}
    {read, timing} = timed(fn -> read_current(req) end)
    record_alias_step(session, timing)

    case read do
      {:act, player_action, intent_source} ->
        Logger.info(
          "intent resolved session=#{session.id} duration_ms=#{timing.elapsed_ms} source=#{intent_source}"
        )

        enqueue_turn(req, player_action, nil)

      {:ask, extraction} ->
        clarification = Intent.build_clarification(extraction, req.raw_action)
        save_clarification(session, clarification, req.raw_action)
        ask_player(session, clarification)
    end
  end

  defp read_current(%Request{} = req) do
    {player_action, intent_source} = build_player_action(req)
    {:act, player_action, intent_source}
  rescue
    e in [Intent.ClarificationNeeded] -> {:ask, e.extraction}
  end

  # Runs `fun` and returns its result with the step timing
  # (`:started_at`, `:elapsed_ms`) record_intent_step/2 takes.
  defp timed(fun) do
    started_at = DateTime.utc_now()
    started = System.monotonic_time(:millisecond)
    result = fun.()
    {result, %{started_at: started_at, elapsed_ms: System.monotonic_time(:millisecond) - started}}
  end

  # The clarification is saved; the play page shows the question.
  defp ask_player(session, clarification) do
    SessionPubSub.broadcast(session.id, {:clarification_needed, clarification})
    {:ok, %{status: :clarification, clarification: clarification}}
  end

  # INTENT_JEV=on: the Jev read drives the turn (TalesForge.AI.Jev). The
  # heuristic reads only when Jev fails or times out.
  defp resolve_and_enqueue_jev(%Request{session: session} = req) do
    req = %{req | context: jev_context(session)}
    {outcome, timing} = timed(fn -> jev_outcome(req) end)

    case outcome do
      {:ask, clarification, meta} ->
        ask_jev(req, Map.put(timing, :meta, meta), clarification)

      # :act or :clarify (an unclear turn plays as words; nothing moves).
      {_kind, player_action, gm, meta} ->
        play_jev(req, Map.put(timing, :meta, meta), {player_action, gm})
    end
  end

  # An attack with no clear target: the player picks whom.
  defp ask_jev(%Request{session: session} = req, timing, clarification) do
    record_intent_step(session, timing)
    save_clarification(session, clarification, req.raw_action)
    ask_player(session, clarification)
  end

  defp play_jev(%Request{session: session} = req, timing, {player_action, gm}) do
    record_intent_step(session, timing)

    Logger.info(
      "intent resolved session=#{session.id} duration_ms=#{timing.elapsed_ms} source=#{timing.meta["source"]}"
    )

    enqueue_turn(req, player_action, gm)
  end

  defp jev_context(session) do
    turn_number = Persist.next_turn_number(session.id)
    session |> Context.build_intent_context() |> Map.put("turn_number", turn_number)
  end

  # What the player sent: a picked option of the pending question, a typed
  # answer to it, or a new message.
  defp reply_kind(%Request{opts: opts, raw_action: raw_action}) do
    option_id = Keyword.get(opts, :option_id)
    clarification_id = Keyword.get(opts, :clarification_id)

    cond do
      option_id && clarification_id -> {:option, clarification_id, option_id}
      clarification_id && raw_action != "" -> {:answer, clarification_id}
      true -> :message
    end
  end

  defp jev_outcome(%Request{} = req) do
    case reply_kind(req) do
      {:option, clarification_id, option_id} ->
        jev_option(req, clarification_id, option_id)

      {:answer, clarification_id} ->
        Jev.resolve(req.context, answered_text(req, clarification_id), never_ask: true)

      :message ->
        Jev.resolve(req.context, req.raw_action)
    end
  end

  # The pending question's words with the player's typed answer.
  defp answered_text(%Request{} = req, clarification_id) do
    pending = get_pending(req.session, clarification_id)
    (pending["raw_action"] || "") <> "\nClarification: " <> req.raw_action
  end

  defp jev_option(%Request{} = req, clarification_id, option_id) do
    pending = get_pending(req.session, clarification_id)
    Jev.resolve_option(pending, pending_option(pending, option_id), req.context)
  end

  defp pending_option(pending, option_id) do
    Enum.find(pending["options"] || [], &(&1["id"] == option_id)) ||
      raise(ArgumentError, "invalid clarification option")
  end

  # Intent extraction + validation (the heuristic or the Jev
  # call, which have their own rows): the Elixir step before the turn job, on
  # the player's clock. `timing` has `:started_at`, `:elapsed_ms` and, in
  # INTENT_JEV=on, `:meta` (the Jev decision); on every path `:meta` has the
  # turn's `path` and `reason` (`TalesForge.AI.Jev.path_meta/2`).
  defp record_intent_step(session, timing) do
    %{
      purpose: "turn.intent",
      latency_ms: timing.elapsed_ms,
      started_at: timing.started_at,
      game_session_id: session.id,
      turn_number: Persist.next_turn_number(session.id)
    }
    |> put_meta(timing[:meta])
    |> Map.merge(Tags.for_world(session.world_state))
    |> Steps.record_one()
  end

  # The Elixir reader read the turn, because INTENT_JEV is off.
  defp record_alias_step(session, timing) do
    meta = Jev.path_meta(:alias, :switch_off)
    record_intent_step(session, Map.put(timing, :meta, meta))
  end

  defp put_meta(step, nil), do: step
  defp put_meta(step, meta), do: Map.put(step, :meta, meta)

  defp build_player_action(%Request{} = req) do
    case reply_kind(req) do
      {:option, clarification_id, option_id} ->
        {resolve_clarification_option(req, clarification_id, option_id), :clarification}

      {:answer, clarification_id} ->
        {Intent.extract_intent(answered_text(req, clarification_id), req.context), :llm}

      :message ->
        resolve_message(req)
    end
  end

  defp resolve_message(%Request{raw_action: raw_action, context: context}) do
    {bundle, source} = Intent.resolve_bundle(raw_action, context)

    if Intent.needs_clarification?(bundle) do
      raise Intent.ClarificationNeeded, extraction: bundle
    end

    {Intent.validate_player_action(bundle, context), source}
  end

  defp resolve_clarification_option(%Request{} = req, clarification_id, option_id) do
    pending = get_pending(req.session, clarification_id)
    option = pending_option(pending, option_id)

    extraction = %TalesForge.Game.Actions.IntentExtraction{
      overall_intent: pending["overall_intent"],
      actions: pending_actions(pending, option),
      primary_index: option["action_index"],
      confidence: pending["confidence"] || 1.0,
      needs_clarification: false
    }

    Intent.validate_player_action(extraction, req.context)
  end

  defp pending_actions(%{"actions" => actions}, _option) when is_list(actions),
    do: Enum.map(actions, &TalesForge.Game.Actions.SingleAction.decode/1)

  defp pending_actions(pending, option), do: [heuristic_from_pending(pending, option)]

  defp heuristic_from_pending(pending, option) do
    TalesForge.Game.Intent.heuristic_intent(
      "#{pending["raw_action"]} (#{option["label"]})",
      %{
        "exits" => [],
        "exit_names" => %{},
        "present_npcs" => [],
        "npc_details" => %{}
      }
    )
    |> Map.get(:actions)
    |> List.first()
  end

  defp get_pending(%GameSession{} = session, clarification_id) do
    pending =
      session.world_state
      |> Map.get("pending_clarification")

    if pending && pending["clarification_id"] == clarification_id do
      pending
    else
      raise ArgumentError, "clarification expired"
    end
  end

  defp reject_if_dead(%GameSession{status: "dead"}), do: {:error, :dead}

  defp reject_if_dead(%GameSession{world_state: world}),
    do: if(Mechanics.dead?(world), do: {:error, :dead}, else: :ok)

  defp require_scene_ready(%GameSession{} = session) do
    if Scene.needs_scene?(session.world_state) do
      ensure_scene(session)
      {:error, :needs_scene}
    else
      :ok
    end
  end

  defp enqueue_scene(session_id) do
    %{session_id: session_id}
    |> ProcessScene.new()
    |> Oban.insert()
    |> case do
      {:ok, _job} ->
        SessionPubSub.broadcast(session_id, {:scene_processing, %{}})
        {:ok, :processing}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # `gm` (INTENT_JEV=on only) adds the GM's quote and an optional note to the
  # job args; without it the args are exactly today's.
  defp enqueue_turn(
         %Request{session: session, raw_action: raw_action, opts: opts},
         %PlayerAction{} = player_action,
         gm
       ) do
    session
    |> clear_clarification()
    |> case do
      {:ok, session} ->
        %{
          session_id: session.id,
          raw_action: raw_action,
          player_action: PlayerAction.encode(player_action)
        }
        |> put_gm_args(gm)
        |> put_founder(Keyword.get(opts, :founder))
        |> put_said(Keyword.get(opts, :said))
        |> put_ask(Keyword.get(opts, :ask))
        |> ProcessTurn.new()
        |> Oban.insert()
        |> turn_enqueued(session.id)
    end
  end

  # The unique check lost a race with another submit: that turn runs (#676).
  defp turn_enqueued({:ok, %Oban.Job{conflict?: true}}, _session_id),
    do: {:error, :turn_in_progress}

  defp turn_enqueued({:ok, _job}, session_id) do
    SessionPubSub.broadcast(session_id, {:turn_processing, %{}})
    {:ok, %{status: :processing}}
  end

  defp turn_enqueued({:error, reason}, _session_id), do: {:error, reason}

  defp put_founder(args, founder) when is_binary(founder), do: Map.put(args, :founder, founder)
  defp put_founder(args, _founder), do: args

  defp put_said(args, true), do: Map.put(args, :said, true)
  defp put_said(args, _said), do: args

  defp put_ask(args, %{"person" => person, "hook" => hook})
       when is_binary(person) and is_binary(hook),
       do: Map.put(args, :ask, %{"person" => person, "hook" => hook})

  defp put_ask(args, _ask), do: args

  defp put_gm_args(args, nil), do: args

  defp put_gm_args(args, %{gm_quote: quote} = gm) do
    args = Map.put(args, :gm_quote, quote)
    if note = gm[:gm_note], do: Map.put(args, :gm_note, note), else: args
  end

  # The stored copy also keeps the player's own words (`"player_text"`), which
  # a picked option plays; the broadcast question is unchanged.
  defp save_clarification(%GameSession{} = session, clarification, raw_action) do
    pending = Map.put(clarification, "player_text", raw_action)
    world_state = Map.put(session.world_state || %{}, "pending_clarification", pending)

    session
    |> GameSession.changeset(%{world_state: world_state})
    |> Repo.update()
  end

  defp clear_clarification(%GameSession{} = session) do
    world_state = Map.delete(session.world_state || %{}, "pending_clarification")

    session
    |> GameSession.changeset(%{world_state: world_state})
    |> Repo.update()
  end
end
