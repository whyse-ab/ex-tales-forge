defmodule TalesForge.Game.Chronicle.Layers.Places do
  @moduledoc """
  The place layer of the slash chips (#947, decision 0037): `/go` to each
  place that is reachable from where the actor is.
  """

  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Layers
  alias TalesForge.Game.Rules.Movement

  @doc "The `/go` commands of the actor, with the places reachable from here."
  @spec go_verbs([Facts.row()], String.t()) :: [map()]
  # The place layer (#947): /go to each place reachable from here.
  def go_verbs(rows, actor) do
    world = Facts.world(rows)

    targets =
      for {id, _hops} <- Movement.reachable(world, Facts.place(rows, actor)),
          do: String.downcase(Movement.name(world, id))

    Layers.verb(Commands.Go, targets)
  end
end
