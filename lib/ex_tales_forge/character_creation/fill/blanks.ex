defmodule TalesForge.CharacterCreation.Fill.Blanks do
  @moduledoc """
  The fillable keys of a draft that the fill on Begin may still write:
  those with no part, that the player has not cleared, and that have no
  declined entry (`TalesForge.CharacterCreation.Fill`).
  """
  alias TalesForge.CharacterCreation.Draft

  @doc "The fillable `keys` of `draft` that are still blank in that sense."
  @spec keys(Draft.t(), [String.t()]) :: [String.t()]
  def keys(%Draft{parts: parts, declined: declined, cleared: cleared}, keys) do
    skip = MapSet.new(Map.keys(parts) ++ Map.keys(declined || %{}) ++ (cleared || []))
    Enum.reject(keys, &MapSet.member?(skip, &1))
  end
end
