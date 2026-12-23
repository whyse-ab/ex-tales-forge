defmodule TalesForge.Characters.Creation.Read.Aliases.Forms do
  @moduledoc """
  The other words that name a canon entry in character creation: the people
  and class forms, and the creation aliases of the adventure's origins, from
  its `occupations.json` (`TalesForge.World.occupations/1`, #1205).
  """

  @forms Map.merge(TalesForge.Characters.Class.words(), %{
           "dwarf" => ["dwarven", "dwarvish", "dwarves"],
           "elf" => ["elven", "elvish", "elves"],
           "half_elf" => ["half-elf", "half-elven", "half elf"],
           "halfling" => ["hobbit"],
           "thief" => ["thieves"]
         })

  @doc "The other words for the entry `id` of `kind`: people, class or origin."
  @spec of(map(), String.t(), String.t()) :: [String.t()]
  def of(%{adventure_id: adventure_id}, "origin", id),
    do: adventure_id |> TalesForge.World.occupations() |> Map.fetch!(:creation) |> Map.get(id, [])

  def of(_canon, _kind, id), do: Map.get(@forms, id, [])
end
