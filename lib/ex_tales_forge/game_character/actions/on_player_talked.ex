defmodule TalesForge.GameCharacter.Actions.OnPlayerTalked do
  @moduledoc """
  The acting character spoke to this NPC: the NPC warms a little to the
  speaker. The turn applies it
  (`TalesForge.Game.Turn.Intentions.apply_all/2`). The NPC keeps no copy of
  the words: memories are short facts from engine events (decision 0009).
  """

  alias TalesForge.GameCharacter.Signals.Turn
  alias TalesForge.Intention

  @relationship_bump 0.05

  @doc "The Intentions of NPC `npc_id` when the player of `turn` spoke to it."
  @spec intentions(String.t(), Turn.t()) :: [Intention.t()]
  def intentions(npc_id, %Turn{} = turn),
    do: [Intention.system(npc_id, {:warm, @relationship_bump}, Turn.world_tick(turn))]
end
