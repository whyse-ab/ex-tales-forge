defmodule TalesForge.Game.Records.Persist do
  @moduledoc """
  The persist step of a turn (the effect at the end of the pipeline): one
  Multi with the session, the turn row, its events (each with the turn
  number), the GM reasoning, the
  fronts and NPC ticks, the work-log push, the GM's NPC updates, the
  characters (`TalesForge.Characters.persist_turn/2`), the NPC Intentions
  of the turn (`TalesForge.Characters.intentions/1`, applied by
  `TalesForge.Game.Intention.Apply.apply_all/2`) and the turn record (the GM
  prompt and the purses, `TalesForge.Game.Records`); then character memory
  and the thought. The NPC initiatives go back in the payload
  (`:npc_initiatives`), and `TalesForge.Game.Instance` broadcasts them
  once the turn has committed.

  `TalesForge.Game.Effects` uses `persist/1` as the default `store`.

  A `%Records.Persist{}` is one write: the session before the turn, the world after
  it, the turn number, the raw action and `ctx` (`:handler`,
  `:mechanical`, `:gm_result`, `:events`, `:sim`, `:founder`,
  `:intention`, the acting character's `TalesForge.Game.Intention`, `:chronicle`,
  the chronicle rows the turn loaded and the facts it booked (`{chronicle, facts}`,
  #930) and the `seq` of the last chronicle row the turn read (`:chronicle_seq`), `:gm_prompt`,
  the messages the GM got (`[]` when none), and `:cast`, the session's GM
  characters after the turn,
  `TalesForge.Characters.Cast`; without it the store loads the cast). The cast
  goes to the `characters` rows, and the rows that live for a scene go
  when the turn ends that scene (`TalesForge.Characters.persist_turn/2`).
  """

  require Logger

  import Ecto.Query, only: [where: 3, select: 3]

  alias TalesForge.AI.GMReasoning
  alias TalesForge.AI.LLM
  alias TalesForge.Characters
  alias TalesForge.Game.Actions.MechanicalResolution
  alias TalesForge.Game.CharacterVoice.MindStep.Leave
  alias TalesForge.Game.CoinLine
  alias TalesForge.Game.Intention.Apply
  alias TalesForge.Game.Processor.Scene
  alias TalesForge.Game.Prose
  alias TalesForge.Game.Records
  alias TalesForge.Game.Records.Events
  alias TalesForge.Game.Records.Persist.Facts
  alias TalesForge.Game.Records.Persist.Mind, as: PersistMind
  alias TalesForge.Game.Rules.Mechanics
  alias TalesForge.Game.Rules.RollLine
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.Turn, as: TurnRow
  alias TalesForge.Repo
  alias TalesForge.Workers.PushWorkLogTurn
  alias TalesForge.World

  @enforce_keys [:session, :world, :number, :raw_action, :ctx]
  defstruct [:session, :world, :number, :raw_action, :ctx]

  @type t :: %__MODULE__{
          session: GameSession.t(),
          world: map(),
          number: pos_integer(),
          raw_action: String.t(),
          ctx: map()
        }

  @doc """
  Persists the turn, with the NPC Intentions it led to. The payload goes to
  the play page; its `:npc_initiatives` are the NPCs that spoke up.
  """
  @spec persist(t()) :: {:ok, map()} | {:error, term()}
  def persist(%__MODULE__{} = store) do
    with {:ok, %{session: session, turn: turn, npc_intentions: initiatives}} <-
           transaction(store),
         moment = moment(store, turn),
         :ok <- after_commit(moment, session),
         world =
           Leave.follow(
             session.id,
             store.world,
             elem(Map.get(store.ctx, :chronicle, {[], []}), 1)
           ),
         thought = store_thought(moment, turn) do
      {:ok,
       %{store | world: world}
       |> payload(%{session: session, turn: turn}, thought)
       |> Map.put(:npc_initiatives, initiatives)}
    end
  end

  # The saved turn as character memory and the thought see it; `actor` is
  # the character whose Intention the turn played.
  defp moment(%__MODULE__{session: session, world: world, ctx: ctx}, turn) do
    %{
      session_id: session.id,
      turn_number: turn.turn_number,
      actor: ctx.intention.character_id,
      events: ctx.events,
      world: world
    }
  end

  defp after_commit(moment, session) do
    # Character memory (board card fc3c9371): scene end moves working
    # memory to short-term; never fails the turn.
    with :ok <- Characters.after_turn(moment) do
      # PR 2 (board card 845b6b15): Jev compression in a task, after commit.
      # This call stays here: through Characters it closes an xref cycle
      # (memory compression -> AI.Jev -> the game modules -> Characters).
      TalesForge.Characters.Memory.Compression.after_turn(session.id, moment.events,
        now: Map.get(moment.world, "world_tick")
      )
    end
  end

  defp payload(
         %__MODULE__{world: world, ctx: ctx} = store,
         %{session: session, turn: turn},
         thought
       ) do
    mechanical = MechanicalResolution.encode(ctx.mechanical)
    provider = LLM.provider()

    %{
      session_id: session.id,
      turn_count: store.number,
      entries: build_entries(store, turn.id, mechanical) ++ thought_entries(turn.id, thought),
      mechanical_resolution: mechanical,
      llm_provider: provider,
      llm_source: LLM.llm_source(provider),
      location_name: Map.get(world, "location_name"),
      world_state: world,
      session_status: session.status,
      needs_scene: Scene.needs_scene?(world)
    }
  end

  # What the present NPCs heard and how long their concerns waited, as
  # Intentions applied in the transaction (`Game.Intention.Apply.apply_all/2`),
  # after the characters write, so the rows mirror them on the next turn as
  # before. None when the character died. Returns the initiative payloads.
  defp npc_intentions(multi, %__MODULE__{world: world} = store) do
    Ecto.Multi.run(multi, :npc_intentions, fn _repo, %{session: saved} ->
      if saved.status == "dead" or Mechanics.dead?(world) do
        {:ok, []}
      else
        {:ok, Apply.apply_all(saved.id, Characters.intentions(heard(store, saved)))}
      end
    end)
  end

  # The ticks that passed for the NPCs: the world after the turn less the
  # session as the turn loaded it. Comparing with `saved` (the session the
  # Multi saved, already the world after) gave 0, so no concern built and no
  # NPC spoke up on its own.
  defp heard(%__MODULE__{session: before, world: world, ctx: ctx} = store, saved) do
    %{
      session_id: saved.id,
      world_state: world,
      handler: ctx.handler,
      raw_action: store.raw_action,
      world_before: before.world_state
    }
  end

  defp transaction(%__MODULE__{} = store) do
    with {:error, _step, reason, _} <- store |> multi() |> Repo.transaction() do
      {:error, reason}
    end
  end

  defp multi(%__MODULE__{session: session} = store) do
    Ecto.Multi.new()
    |> lock_session(session.id)
    |> Facts.multi_insert(store)
    |> turn_rows(store)
    |> world_rows(store)
  end

  # The session row, the turn and what the GM wrote down about it.
  defp turn_rows(multi, %__MODULE__{session: session, world: world, ctx: ctx} = store) do
    multi
    |> Ecto.Multi.update(:session, GameSession.changeset(session, session_attrs(world)))
    |> Ecto.Multi.insert(:turn, turn_changeset(store))
    |> push_work_log(Map.get(ctx, :founder))
    |> GMReasoning.multi_insert(
      %GMReasoning.At{session_id: session.id, tick: Map.get(world, "world_tick")},
      ctx.gm_result
    )
  end

  # What the turn did to the world: events, fronts, NPCs and characters.
  defp world_rows(multi, %__MODULE__{session: session, ctx: ctx} = store) do
    multi
    |> insert_events(store)
    |> World.persist_fronts(session.id, ctx.sim)
    |> Characters.persist_turn(character_steps(session, ctx))
    |> PersistMind.apply_multi(store)
    |> npc_intentions(store)
    |> Records.multi_upsert(store)
  end

  # The session's turn lock, held until the transaction ends: the backstop
  # behind TalesForge.Game.Instance, which already runs one turn at a time,
  # for a turn from anywhere else (another machine, a script). Postgres has
  # no Ecto API for advisory locks. The first key keeps these locks apart
  # from other advisory locks (Oban's).
  @lock_class 10_006

  defp lock_session(multi, session_id) do
    Ecto.Multi.run(multi, :session_lock, fn repo, _changes ->
      repo.query("SELECT pg_advisory_xact_lock($1, hashtext($2))", [@lock_class, session_id])
    end)
  end

  # What the character steps of the turn need. Goods and coin are not here:
  # they move only on the chronicle (#920).
  defp character_steps(session, ctx),
    do: ctx |> Map.take([:sim, :events, :cast]) |> Map.put(:session_id, session.id)

  defp turn_changeset(%__MODULE__{session: session, ctx: ctx} = store) do
    TurnRow.changeset(%TurnRow{}, %{
      game_session_id: session.id,
      turn_number: store.number,
      player_action: store.raw_action,
      narrative: Prose.plain(ctx.gm_result.narrative),
      mechanical_resolution: MechanicalResolution.encode(ctx.mechanical),
      founder: Map.get(ctx, :founder)
    })
  end

  # Each event of the turn, with the number of the turn that wrote it.
  defp insert_events(multi, %__MODULE__{session: session, number: number, ctx: ctx}) do
    ids = %{"game_session_id" => session.id, "turn_number" => number}
    Events.multi_insert(multi, ids, ctx.events)
  end

  # A founder's turn queues one work-log push to Workflow in the turn
  # transaction (TalesForge.Workers.PushWorkLogTurn). The turn makes no HTTP call.
  defp push_work_log(multi, founder) when is_binary(founder) and founder != "" do
    Oban.insert(multi, :work_log_push, fn %{turn: turn} -> PushWorkLogTurn.job(turn) end)
  end

  defp push_work_log(multi, _founder), do: multi

  defp session_attrs(world_state) do
    if Mechanics.dead?(world_state),
      do: %{world_state: world_state, status: "dead"},
      else: %{world_state: world_state}
  end

  @doc "The number of the session's next turn (1 for the first)."
  @spec next_turn_number(String.t()) :: pos_integer()
  def next_turn_number(session_id) do
    TurnRow
    |> where([t], t.game_session_id == ^session_id)
    |> select([t], max(t.turn_number))
    |> Repo.one()
    |> Kernel.||(0)
    |> Kernel.+(1)
  end

  # Board card 845b6b15, PR 3: the player character's thought, stored on the
  # turn and shown in the play stream.
  defp store_thought(moment, turn) do
    case Characters.thought(moment) do
      nil ->
        nil

      thought ->
        turn |> Ecto.Changeset.change(thought: thought) |> Repo.update!()
        thought
    end
  rescue
    e ->
      Logger.warning("thought not stored session=#{moment.session_id} #{Exception.message(e)}")
      nil
  end

  defp thought_entries(_turn_id, nil), do: []

  defp thought_entries(turn_id, thought), do: [Characters.thought_entry(turn_id, thought)]

  defp build_entries(%__MODULE__{raw_action: raw_action, ctx: ctx}, turn_id, mechanical) do
    [
      %{id: "#{turn_id}-player", role: "player", text: raw_action},
      %{
        id: "#{turn_id}-gm",
        role: "gm",
        text: Prose.plain(ctx.gm_result.narrative),
        roll: RollLine.text(mechanical),
        coins: ctx.events |> CoinLine.record() |> CoinLine.text()
      }
    ]
  end
end
