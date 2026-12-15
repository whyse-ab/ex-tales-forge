defmodule TalesForge.Game.Chronicle.Hooks.Moves do
  @moduledoc """
  The allowed moves of an NPC as lines for the GM prompt (#899, #950). The GM
  sees `/go` only to the exits of the NPC's place (`Movement.exits/2`). That
  is the same set as "Available exits" in the prompt. The GM never gets the
  map. The slash chips and Jev's catalogue keep their own lists.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Rules.Movement

  @doc """
  One line for each command and target in `allowed`. `/go` keeps only the
  exits of the place of `npc`.
  """
  @spec lines([Facts.row()], String.t(), [Facts.allowed()]) :: [String.t()]
  def lines(rows, npc, allowed) do
    world = Facts.world(rows)

    exits =
      for id <- Movement.exits(world, Facts.place(rows, npc)),
          do: String.downcase(Movement.name(world, id))

    Enum.flat_map(allowed, &line(&1, exits))
  end

  defp line(%{verb: verb, targets: []}, _exits), do: [verb]

  defp line(%{verb: "/go", targets: targets}, exits),
    do: for(t <- targets, t in exits, do: "/go #{t}")

  defp line(%{verb: verb, targets: targets}, _exits), do: Enum.map(targets, &"#{verb} #{&1}")
end
