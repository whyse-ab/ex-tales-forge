defmodule TalesForge.CharacterCreation.Parts.OldCore do
  @moduledoc """
  The people, class and origin of a GM agreement stored before parts existed
  (`TalesForge.CharacterCreation.Parts.Stored`). The GM no longer sends them,
  so a `Proposal` has no such fields, but an old stored one still holds them.
  """

  @core [{"people", :people_id}, {"class", :class_id}, {"origin", :origin_id}]

  @doc "The core writes the old `agreed` map holds (a nil value writes nothing)."
  @spec writes(map()) :: [{String.t(), String.t() | nil, nil}]
  def writes(agreed), do: for({key, field} <- @core, do: {key, Map.get(agreed, field), nil})
end
