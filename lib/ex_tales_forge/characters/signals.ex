defmodule TalesForge.Characters.Signals.Turn do
  @moduledoc """
  A finished turn as `TalesForge.Characters.Signals.intentions/1` sees it:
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

  alias TalesForge.Turn.ActionHandler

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

  def tick_delta(%__MODULE__{handler: handler}), do: ActionHandler.tick_delta(handler)
end

defmodule TalesForge.Characters.Moment do
  @moduledoc """
  A saved turn as character memory (`TalesForge.Characters.Memory.Log.on_turn/1`)
  and the thought (`TalesForge.Characters.Thought.for_turn/1`) see it: the
  session, the turn number, the turn's events, the world after the turn and
  `actor`, the slug of the character whose
  Intention the turn played (`TalesForge.Turn.Intention`). Neither asks who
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

defmodule TalesForge.Characters.Signals do
  @moduledoc """
  What a finished turn means for the present NPCs, as Intentions
  (`TalesForge.Turn.Intention`, `by: :system`) for the turn to apply
  (`TalesForge.Turn.Intentions.apply_all/2`), in this order:

    1. time passed, for every present NPC (`Characters.Actions.ReactToTime`);
    2. the player spoke to a present NPC (`Characters.Actions.OnPlayerTalked`).

  Before refactor step 10e these were Jido signals to the NPC agents, which
  wrote after the commit; a missing agent dropped its signal.
  """

  alias TalesForge.Characters.Actions.{OnPlayerTalked, ReactToTime}
  alias TalesForge.Characters.Signals.Turn
  alias TalesForge.Turn.Intention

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
  (`TalesForge.Turn.Intentions.apply_all/2`). The NPC keeps no copy of
  the words: memories are short facts from engine events (decision 0009).
  """

  alias TalesForge.Characters.Signals.Turn
  alias TalesForge.Turn.Intention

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
  (`TalesForge.Turn.Intentions.apply_all/2`).
  """

  alias TalesForge.Characters.Signals.Turn
  alias TalesForge.Turn.Intention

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
  `TalesForge.Turn.Instance` broadcasts it to the play page with
  `broadcast/2` once the turn has committed.
  """
  alias TalesForge.Characters.Rows

  alias TalesForge.Characters.{Agency, Person}
  alias TalesForge.Turn.Sessions.PubSub, as: SessionPubSub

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
  (`TalesForge.Characters.Agency.initiative_text/1`) or is not in the session.
  """
  @spec speak_up(Ecto.UUID.t(), String.t(), integer() | nil) :: {:ok, payload()} | :none
  def speak_up(session_id, npc_id, world_tick) when is_binary(session_id) and is_binary(npc_id) do
    case Rows.get(session_id, npc_id) do
      %Person{} = inst ->
        if Map.get(inst.runtime_state, "initiative_emitted", false) do
          :none
        else
          :ok = Agency.mark_initiative_emitted(inst, world_tick)
          payload(inst, Agency.initiative_text(inst), world_tick)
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
       concern_priority: Agency.concern_priority(inst),
       world_tick: world_tick
     }}
  end
end
