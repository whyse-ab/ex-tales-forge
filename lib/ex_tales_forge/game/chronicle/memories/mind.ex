defmodule TalesForge.Game.Chronicle.Memories.Mind do
  @moduledoc """
  Earned dossier memory rows for sharp character trust shifts (#1238,
  decision 0116). Keyed by `"mind:<character id>:<turn number>"` with the
  character's full name as title so `PlayCharacterView.about/2` shows them
  under "What you know". The shift titles and the dedupe of #1240 are in
  `TalesForge.Game.Chronicle.Memories.MindNotes`. Pure.
  """

  @doc "Builds idempotent `memory` rows for each player character, or `[]`."
  @spec build([map()], map()) :: [map()]
  defdelegate build(rows, info), to: TalesForge.Game.Chronicle.Memories.MindNotes
end
