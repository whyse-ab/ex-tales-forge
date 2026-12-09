defmodule TalesForge.GameCharacter.Signals do
  @moduledoc """
  What a finished turn means for the present NPCs, as Intentions
  (`TalesForge.Intention`, `by: :system`) for the turn to apply
  (`TalesForge.Game.Turn.Intentions.apply_all/2`), in this order:

    1. time passed, for every present NPC (`GameCharacter.Actions.ReactToTime`);
    2. the player spoke to a present NPC (`GameCharacter.Actions.OnPlayerTalked`).

  Before refactor step 10e these were Jido signals to the NPC agents, which
  wrote after the commit; a missing agent dropped its signal.
  """

  alias TalesForge.GameCharacter.Actions.{OnPlayerTalked, ReactToTime}
  alias TalesForge.GameCharacter.Signals.Turn
  alias TalesForge.Intention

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
