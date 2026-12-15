defmodule TalesForge.Game.Resolution.WorldStep do
  @moduledoc """
  The world step after a turn or a booked move: the events of what the
  player did (`TalesForge.Game.Events.from_turn/1`), one world-sim tick of
  the session's fronts and people, the people who arrived, and the world as
  the character perceives it. The board step (`TalesForge.Game.Resolution`)
  and a booked `move` (`TalesForge.Game.Chronicle.Move`) use it, so the world
  ticks in one place.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Events
  alias TalesForge.Game.Rules.Arrivals
  alias TalesForge.World.Perception

  @doc """
  The events of `turn` with the fronts and people of `session_id`, then one
  world-sim tick of them and the people who arrived. Gives the events and
  the sim.
  """
  @spec simulate(Events.Turn.t(), Ecto.UUID.t()) :: {[map()], map()}
  def simulate(%Events.Turn{} = turn, session_id) do
    fronts = TalesForge.World.sim_fronts(session_id)
    people = Characters.sim_people(session_id)
    events = Events.from_turn(%{turn | fronts: fronts, people: people})
    {:ok, sim} = TalesForge.World.tick(%{fronts: fronts, people: people, events: events})
    Arrivals.after_tick({events, sim}, people, turn.world_after)
  end

  @doc """
  The world as the character perceives it after the tick: who the fronts
  moved in, no situation line about a hidden event, the public facts.
  """
  @spec perceived(map(), [map()], map()) :: map()
  def perceived(world, events, sim) do
    hidden = Enum.reject(events, & &1["player_aware"])

    world
    |> Arrivals.present(sim.people)
    |> Perception.scrub_situation_lines(hidden)
    |> Perception.snapshot_public_facts(sim.fronts ++ sim.people)
    |> Arrivals.put(sim)
  end
end
