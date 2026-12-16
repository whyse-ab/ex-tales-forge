defmodule TalesForge.Game.Chronicle.Commands.Skills do
  @moduledoc """
  `/skills` (#980): the skills of the actor with their levels, read from
  its `skills` fact (`TalesForge.Game.Chronicle.Skills`). Passive and action
  skills alike (decision 0052). Books nothing.
  """

  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Skills

  @behaviour Grammar

  @impl true
  def grammar, do: Grammar.new("/skills", "See your skills and their levels.", [])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, _args) do
    case Enum.sort(Skills.sheet(rows, actor)["skills"]) do
      [] -> {:ok, [], "You have no skills yet."}
      skills -> {:ok, [], "Your skills: #{Enum.map_join(skills, ", ", &level/1)}."}
    end
  end

  defp level({skill, n}), do: "#{skill} #{n}"
end
