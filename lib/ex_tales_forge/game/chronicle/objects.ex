defmodule TalesForge.Game.Chronicle.Objects do
  @moduledoc """
  Issue #980 (decision 0052): the smart objects of the chronicle. A smart
  object is a container of the object tree (#990) that offers an action
  verb, as in The Sims. The table below gives, for each smart object, the
  verb, the skill it needs, the tool it needs (or nil) and its difficulty.
  The difficulty comes off the effective skill level of the check.

  The place and the state of the object come from the tree and the
  container facts (`TalesForge.Game.Chronicle.Containers`). An object
  offers its verb to `actor` when the object is in the room of the actor,
  the object is locked, the actor has a level above 0 in the skill, and the
  actor carries the tool. Players and NPCs use the same rule, read from
  their facts. Pure.
  """

  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Skills
  alias TalesForge.Game.Rules.Mechanics

  @typedoc "What a smart object offers."
  @type object :: %{
          verb: String.t(),
          skill: String.t(),
          tool: String.t() | nil,
          difficulty: non_neg_integer()
        }

  @objects %{
    "crate" => %{verb: "/pick", skill: "lockpicking", tool: "lockpicks", difficulty: 2}
  }

  @doc "The verbs that the smart objects here offer to `actor`."
  @spec verbs([Facts.row()], String.t()) :: [String.t()]
  def verbs(rows, actor) do
    for {id, object} <- here(rows, actor),
        ready(rows, actor, {id, object}) == :ok,
        uniq: true,
        do: object.verb
  end

  @doc """
  The smart object here that offers `verb` to `actor`: `{:ok, id, object}`,
  or `{:refused, reason}` with a plain reason when no locked object here
  has the verb, or when the actor has no skill or no tool for it.
  """
  @spec offer([Facts.row()], String.t(), String.t()) ::
          {:ok, String.t(), object()} | {:refused, String.t()}
  def offer(rows, actor, verb) do
    case for({id, %{verb: ^verb} = object} <- here(rows, actor), do: {id, object}) do
      [] ->
        {:refused, "nothing here can be used with #{verb}"}

      [{id, object} | _] ->
        with :ok <- ready(rows, actor, {id, object}), do: {:ok, id, object}
    end
  end

  # The locked smart objects in the room of `actor`.
  defp here(rows, actor) do
    room = Containers.holder(rows, actor)

    for {id, object} <- @objects,
        room != nil and Containers.holder(rows, id) == room,
        Containers.locked?(rows, id),
        do: {id, object}
  end

  defp ready(rows, actor, {_id, %{skill: skill, tool: tool}}) do
    cond do
      level(rows, actor, skill) <= 0 -> {:refused, "you have no skill in #{skill}"}
      tool != nil and not carries?(rows, actor, tool) -> {:refused, "you carry no #{tool}"}
      true -> :ok
    end
  end

  defp level(rows, actor, skill), do: Mechanics.raw_level(Skills.sheet(rows, actor), skill)

  defp carries?(rows, actor, tool),
    do: Enum.any?(Facts.inventory(rows, actor), &(&1.id == tool))
end
