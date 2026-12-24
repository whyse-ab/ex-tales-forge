defmodule TalesForge.Characters.Mind.Trace do
  @moduledoc """
  Attaches before-state and scene-fact fields onto `Mind.deltas()` for the
  turn trace (#1238, decision 0116). Pure.
  """

  alias TalesForge.Characters.Mind.Moves

  @doc "Merges before values, move kind, facts floor and scene facts into `deltas`."
  @spec enrich(map(), {map(), map()}, {map(), {Moves.kind(), boolean()}}) :: map()
  def enrich(deltas, {definition, move}, {before, {kind, floor?}}) do
    Map.merge(deltas, %{
      trust_before: before.trust,
      mood_before: before.mood,
      posture_before: before.posture_id,
      move_kind: kind,
      facts_floor?: floor?,
      witnesses: move[:witnesses] |> List.wrap() |> Enum.uniq(),
      posture_witness?: Moves.witness?(definition, move),
      evidence?: Moves.evidence?(definition, move)
    })
  end
end
