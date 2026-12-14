defmodule TalesForge.Characters.NpcIntentions.Turn do
  @moduledoc """
  A finished turn as `TalesForge.Characters.NpcIntentions.intentions/1` sees it:
  the session, the world after the turn, the action handler, the player's
  words and, when known, the world before the turn (for the tick delta).
  """

  @enforce_keys [:session_id, :world_state, :handler, :raw_action]
  defstruct [:session_id, :world_state, :handler, :raw_action, world_before: nil]

  @type t :: %__MODULE__{
          session_id: String.t(),
          world_state: map(),
          handler: map(),
          raw_action: String.t() | nil,
          world_before: map() | nil
        }

  alias TalesForge.Game.Rules.Actions

  @doc "The world tick after the turn."
  @spec world_tick(t()) :: integer()
  def world_tick(%__MODULE__{world_state: world_state}), do: Map.get(world_state, "world_tick", 0)

  @doc """
  The ticks that passed: the world tick after the turn less `world_before`'s,
  or the handler's tick delta when `world_before` has no tick.
  """
  @spec tick_delta(t()) :: integer()
  def tick_delta(%__MODULE__{world_before: %{"world_tick" => before}} = turn)
      when is_integer(before),
      do: world_tick(turn) - before

  def tick_delta(%__MODULE__{handler: handler}), do: Actions.tick_delta(handler)
end

defmodule TalesForge.Characters.Moment do
  @moduledoc """
  A saved turn as character memory (`TalesForge.Characters.Memory.Log.on_turn/1`)
  and the thought (`TalesForge.Characters.Thought.for_turn/1`) see it: the
  session, the turn number, the turn's events, the world after the turn and
  `actor`, the slug of the character whose
  Intention the turn played (`TalesForge.Game.Intention`). Neither asks who
  controls a character.
  """

  defstruct [:session_id, :turn_number, :actor, events: [], world: %{}]

  @typedoc "A saved turn, for memory and the thought."
  @type t :: %__MODULE__{
          session_id: Ecto.UUID.t(),
          turn_number: integer(),
          actor: String.t() | nil,
          events: [map()],
          world: map()
        }
end

defmodule TalesForge.Characters.NpcIntentions do
  @moduledoc """
  What a finished turn means for the present NPCs, as Intentions
  (`TalesForge.Game.Intention`, `by: :system`) for the turn to apply
  (`TalesForge.Game.Intention.Apply.apply_all/2`), in this order:

    1. time passed, for every present NPC (`Characters.Actions.ReactToTime`);
    2. the player spoke to a present NPC (`Characters.Actions.OnPlayerTalked`).

  Before refactor step 10e these were Jido signals to the NPC agents, which
  wrote after the commit; a missing agent dropped its signal.
  """

  alias TalesForge.Characters.Actions.{OnPlayerTalked, ReactToTime}
  alias TalesForge.Characters.NpcIntentions.Turn
  alias TalesForge.Game.Intention

  @doc "The present NPCs' Intentions after `turn`: time passed and talked to."
  @spec intentions(Turn.t()) :: [Intention.t()]
  def intentions(%Turn{handler: handler} = turn) do
    present = Map.get(turn.world_state, "present_npcs", [])
    target = if speak_to_npc?(handler), do: handler.target

    Enum.flat_map(present, &ReactToTime.intentions(&1, turn)) ++
      talked(target in present && target, turn)
  end

  # Only a present NPC hears it, as only present NPCs had agents before.
  defp talked(false, _turn), do: []
  defp talked(npc_id, turn), do: OnPlayerTalked.intentions(npc_id, turn)

  defp speak_to_npc?(%{handler: "speak", target: target}) when is_binary(target), do: true
  defp speak_to_npc?(_), do: false
end

defmodule TalesForge.Characters.Actions.OnPlayerTalked do
  @moduledoc """
  The acting character spoke to this NPC: the NPC warms a little to the
  speaker. The turn applies it
  (`TalesForge.Game.Intention.Apply.apply_all/2`). The NPC keeps no copy of
  the words: memories are short facts from engine events (decision 0009).
  """

  alias TalesForge.Characters.NpcIntentions.Turn
  alias TalesForge.Game.Intention

  @relationship_bump 0.05

  @doc "The Intentions of NPC `npc_id` when the player of `turn` spoke to it."
  @spec intentions(String.t(), Turn.t()) :: [Intention.t()]
  def intentions(npc_id, %Turn{} = turn),
    do: [Intention.system(npc_id, {:warm, @relationship_bump}, Turn.world_tick(turn))]
end

defmodule TalesForge.Characters.Actions.ReactToTime do
  @moduledoc """
  Time passed for a present NPC: its concern waits `delta_ticks` longer
  (`{:wait, delta}`), and it speaks up when the concern has waited long
  enough (`:speak_up`). The turn applies both
  (`TalesForge.Game.Intention.Apply.apply_all/2`).
  """

  alias TalesForge.Characters.NpcIntentions.Turn
  alias TalesForge.Game.Intention

  @doc "The Intentions of NPC `npc_id` when the time of `turn` passed."
  @spec intentions(String.t(), Turn.t()) :: [Intention.t()]
  def intentions(npc_id, %Turn{} = turn) do
    tick = Turn.world_tick(turn)

    [
      Intention.system(npc_id, {:wait, Turn.tick_delta(turn)}, tick),
      Intention.system(npc_id, :speak_up, tick)
    ]
  end
end

defmodule TalesForge.Characters.Initiative do
  @moduledoc """
  An NPC speaking up about a concern that has waited long enough.

  The turn applies a `:speak_up` Intention with `speak_up/3` in its
  transaction and returns the payload in the turn's `:npc_initiatives`;
  `TalesForge.Game.Instance` broadcasts it to the play page with
  `broadcast/2` once the turn has committed.

  It also holds what a pack NPC does on its own: the world-sim tick's view
  of the session's NPCs and its save, and the concern that waits, escalates
  and makes the NPC speak up.
  """
  alias TalesForge.Characters.{People, Person}
  alias TalesForge.Game.Sessions.PubSub, as: SessionPubSub
  alias TalesForge.Repo

  @typedoc "What the play page shows when an NPC speaks up."
  @type payload :: %{
          session_id: Ecto.UUID.t(),
          npc_id: String.t(),
          npc_name: String.t(),
          text: String.t(),
          concern_priority: integer(),
          world_tick: integer() | nil
        }

  @doc """
  Marks the NPC's initiative as spoken at `world_tick` and returns its
  payload; `:none` when the NPC has spoken already, has no line to say
  (`initiative_text/1`) or is not in the session.
  """
  @spec speak_up(Ecto.UUID.t(), String.t(), integer() | nil) :: {:ok, payload()} | :none
  def speak_up(session_id, npc_id, world_tick) when is_binary(session_id) and is_binary(npc_id) do
    case People.get(session_id, npc_id) do
      %Person{} = inst ->
        if Map.get(inst.runtime_state, "initiative_emitted", false) do
          :none
        else
          :ok = mark_initiative_emitted(inst, world_tick)
          payload(inst, initiative_text(inst), world_tick)
        end

      nil ->
        :none
    end
  end

  @doc "Sends an initiative payload to the session's play page."
  @spec broadcast(Ecto.UUID.t(), payload()) :: :ok
  def broadcast(session_id, payload) do
    SessionPubSub.broadcast(session_id, {:npc_initiative, payload})
    :ok
  end

  defp payload(_inst, nil, _world_tick), do: :none

  defp payload(inst, text, world_tick) do
    {:ok,
     %{
       session_id: inst.row.game_session_id,
       npc_id: inst.npc_id,
       npc_name: Map.get(inst.personality, "name", inst.npc_id),
       text: text,
       concern_priority: concern_priority(inst),
       world_tick: world_tick
     }}
  end

  @doc """
  The session's NPCs as the world-sim tick takes them
  (`TalesForge.World.Tick.tick/1`): id, definition and runtime state.
  """
  @spec sim_people(Ecto.UUID.t()) :: [map()]
  def sim_people(session_id) when is_binary(session_id) do
    Enum.map(People.list(session_id), &to_sim/1)
  end

  @doc """
  The world-sim tick's people (`sim.people`) saved onto their rows, as
  steps of `multi`; each row is read in the step, so it sees the steps
  before it. The tick's people were read before the turn's trade, so their
  stock and coins are left as the row has them (`TalesForge.Characters.People.changeset/2`).
  """
  @spec persist_tick_multi(Ecto.Multi.t(), Ecto.UUID.t(), map()) :: Ecto.Multi.t()
  def persist_tick_multi(multi, session_id, sim) when is_map(sim) do
    Enum.reduce(Map.get(sim, :people, []), multi, fn person, acc ->
      id = npc_id(person)

      Ecto.Multi.run(acc, {:npc, id}, fn _repo, _changes ->
        persist_tick(People.get(session_id, id), runtime(person))
      end)
    end)
  end

  defp persist_tick(%Person{} = inst, runtime),
    do: inst |> People.changeset(runtime) |> Repo.update()

  defp persist_tick(nil, _runtime), do: {:ok, nil}

  @doc """
  The NPC's current concern waits `delta_ticks` longer and escalates when
  it has waited long enough. Returns the concern's priority, its wait and
  whether the NPC is ready to speak up, or `:ok` when it has no concern.
  """
  @spec adjust_concern(Ecto.UUID.t(), String.t(), integer()) :: :ok | {:ok, map()}
  def adjust_concern(session_id, npc_id, delta_ticks) when is_integer(delta_ticks) do
    case People.get(session_id, npc_id) do
      %Person{runtime_state: %{"current_concern" => %{} = concern}} = inst ->
        wait_on_concern(inst, concern, delta_ticks)

      _ ->
        :ok
    end
  end

  # The concern waits `delta_ticks` longer, and escalates when it has waited
  # long enough.
  defp wait_on_concern(%Person{runtime_state: runtime} = inst, concern, delta_ticks) do
    waited = Map.get(runtime, "concern_wait_ticks", 0) + delta_ticks
    old_priority = Map.get(concern, "priority", 0)
    initiative_ready? = waited >= 4 and old_priority >= 8 and not initiative_emitted?(inst)
    {waiting, concern} = maybe_escalate_concern(waited, concern)
    priority = Map.get(concern, "priority", 0)

    runtime =
      runtime
      |> Map.put("current_concern", concern)
      |> Map.put("concern_wait_ticks", waiting)
      |> maybe_reset_initiative_emitted(old_priority, priority)

    People.update!(inst, runtime)

    {:ok,
     %{
       concern_priority: priority,
       concern_wait_ticks: waiting,
       initiative_pending: initiative_ready?
     }}
  end

  @doc """
  What the NPC says when it speaks up about its concern; `nil` when it has
  no line written for it, so the play page shows nothing rather than a
  stage direction with no speech.
  """
  @spec initiative_text(Person.t()) :: String.t() | nil
  def initiative_text(%Person{npc_id: "worried_merchant"} = inst) do
    focus =
      inst.runtime_state
      |> Map.get("current_concern", %{})
      |> Map.get("focus", "the stolen ledger")

    case focus do
      "stolen ledger" ->
        "Henrik Bale steps toward you, voice tight. \"Please — if you've heard who took that ledger, tell me before rumors spread.\""

      "ruined reputation" ->
        "Henrik glances at the crowd, then lowers his voice. \"I can't afford another whisper campaign against my name.\""

      _ ->
        "Henrik Bale wrings his hands. \"It's this business with #{focus} — I need answers.\""
    end
  end

  def initiative_text(%Person{npc_id: "marta_kellen"} = inst) do
    focus =
      inst.runtime_state
      |> Map.get("current_concern", %{})
      |> Map.get("focus", "the missing ledger")

    case focus do
      "missing ledger" ->
        "Marta wipes the bar and catches your eye. \"That ledger didn't walk off on its own. If you've heard anything, I need to know before sundown.\""

      "unwanted attention in her tavern" ->
        "Marta's voice stays low but firm. \"Too many strangers tonight. Keep your business quiet, or take it outside.\""

      _ ->
        "Marta hesitates, then speaks up. \"Something's been bothering me — #{focus}.\""
    end
  end

  def initiative_text(%Person{}), do: nil

  @doc "Marks that the NPC has spoken up about its concern, at `world_tick`."
  @spec mark_initiative_emitted(Person.t(), integer() | nil) :: :ok
  def mark_initiative_emitted(%Person{} = inst, world_tick) do
    runtime =
      inst.runtime_state
      |> Map.put("initiative_emitted", true)
      |> Map.put("initiative_emitted_at_tick", world_tick)

    People.update!(inst, runtime)
    :ok
  end

  @doc "The priority of the NPC's current concern, 0 when it has none."
  @spec concern_priority(Person.t() | nil) :: integer()
  def concern_priority(%Person{} = inst) do
    case Map.get(inst.runtime_state, "current_concern") do
      %{} = concern -> Map.get(concern, "priority", 0)
      _ -> 0
    end
  end

  def concern_priority(nil), do: 0

  defp to_sim(%Person{} = inst) do
    %{
      npc_id: inst.npc_id,
      definition: inst.personality,
      runtime_state: inst.runtime_state
    }
  end

  defp npc_id(%{npc_id: id}), do: id
  defp npc_id(%{"npc_id" => id}), do: id

  defp runtime(%{runtime_state: state}), do: state
  defp runtime(%{"runtime_state" => state}), do: state

  defp maybe_escalate_concern(waiting, concern) when waiting >= 4 do
    priority = min(10, Map.get(concern, "priority", 5) + 1)
    maybe_escalate_concern(waiting - 4, Map.put(concern, "priority", priority))
  end

  defp maybe_escalate_concern(waiting, concern), do: {waiting, concern}

  defp initiative_emitted?(%Person{} = inst),
    do: Map.get(inst.runtime_state, "initiative_emitted", false)

  defp maybe_reset_initiative_emitted(runtime, old_priority, new_priority)
       when new_priority > old_priority do
    runtime
    |> Map.put("initiative_emitted", false)
    |> Map.delete("initiative_emitted_at_tick")
  end

  defp maybe_reset_initiative_emitted(runtime, _old_priority, _new_priority), do: runtime
end
