defmodule TalesForge.CharacterCreation.Story do
  @moduledoc """
  What the creation page leaves on the character, next to the sheet that
  `TalesForge.CharacterCreation.Derive` makes
  (docs/ui-suggestions/2026-12-03-character-creation, "Data"): the story
  part (`backstory`), the transcript and, when they are set, the Look part
  (`appearance`, for a later portrait), the Carry part (`personality`) and the
  Pronouns part (`pronouns`). A part that is not set is not a key. Used by
  `TalesForge.CharacterCreation.Begin`.
  """

  alias TalesForge.CharacterCreation.Parts

  @texts [{"appearance", "look"}, {"personality", "carry"}, {"pronouns", "pronouns"}]

  @doc "The keys to merge into the character map, from the draft's `parts` and its `talk`."
  @spec build(Parts.t(), map()) :: %{optional(String.t()) => term()}
  def build(parts, talk) do
    texts =
      for {name, key} <- @texts, value = Parts.value(parts, key), into: %{}, do: {name, value}

    Map.merge(texts, %{
      "backstory" => Parts.value(parts, "paragraph"),
      "transcript" =>
        for({role, text} <- talk.turns, do: %{"role" => to_string(role), "text" => text})
    })
  end
end
