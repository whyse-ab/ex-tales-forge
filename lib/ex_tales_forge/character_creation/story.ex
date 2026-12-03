defmodule TalesForge.CharacterCreation.Story do
  @moduledoc """
  What the creation conversation leaves on the character, next to the sheet
  that `TalesForge.CharacterCreation.Derive` makes
  (docs/ui-suggestions/2026-12-03-character-creation, "Data"): the agreed
  paragraph (`backstory`), the slip, the transcript and, when the player gave
  them, the `appearance` and `personality` cues. A cue the player never gave is
  not a key. Used by `TalesForge.CharacterCreation.Begin`. Plain maps (the
  agreed proposal and the conversation), so there is no compile-time cycle.
  """

  @doc "The keys to merge into the character map."
  @spec build(map(), map()) :: %{optional(String.t()) => term()}
  def build(agreed, talk) do
    slip = talk.slip
    cues = %{"appearance" => slip.appearance, "personality" => slip.personality}

    Map.merge(Map.reject(cues, fn {_key, cue} -> is_nil(cue) end), %{
      "backstory" => agreed.paragraph,
      "slip" => %{"name" => slip.name, "origin" => slip.origin, "line" => slip.line},
      "transcript" =>
        for({role, text} <- talk.turns, do: %{"role" => to_string(role), "text" => text})
    })
  end
end
