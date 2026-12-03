defmodule TalesForge.CharacterCreation.Agreed do
  @moduledoc """
  What the player and the GM have agreed so far: the last `accept`
  `TalesForge.CharacterCreation.Proposal` (a map here), kept while the talk goes on.

  The core is the name, the people, the class, the origin, one line and the
  paragraph. Once it is agreed the GM keeps talking while the player adds
  clothing, personality, backstory and leanings, and each later `accept` folds
  into what is agreed: a field the reply leaves out (null) keeps its agreed
  value, so a later reply can never drop one. The leanings
  (`TalesForge.CharacterCreation.Leanings`) merge word by word. A reply that is not an `accept` (a question,
  or a refusal of a new idea) leaves the agreement as it was.
  """

  alias TalesForge.CharacterCreation.Leanings

  # Works on plain maps (the `Proposal` struct), so that `Proposal` can call it
  # without the two modules depending on each other at compile time.

  @fields ~w(name people_id class_id origin_id line paragraph appearance personality leanings)a
  @core ~w(name people_id class_id origin_id line paragraph)a

  @doc """
  The agreement after `proposal`: the reply folded into `agreed` when it is an
  `accept`, else `agreed` itself (`nil` while nothing is agreed).
  """
  @spec merge(map() | nil, map()) :: map() | nil
  def merge(nil, %{move: :accept} = proposal), do: proposal

  def merge(agreed, %{move: :accept} = proposal),
    do: Map.merge(proposal, Map.take(agreed, @fields), &keep/3)

  def merge(agreed, _proposal), do: agreed

  # The leanings merge word by word; any other field is kept when the reply has none.
  defp keep(:leanings, new, old), do: Leanings.merge(old, new)
  defp keep(_key, new, old), do: new || old

  @doc "True when every field of the core is there."
  @spec complete?(map()) :: boolean()
  def complete?(proposal), do: Enum.all?(@core, &Map.get(proposal, &1))
end
