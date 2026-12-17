defmodule TalesForge.Game.Chronicle.Commands.Skills do
  @moduledoc """
  `/skills` (#980): the skills of the actor with their levels, read from
  its `skills` fact (`TalesForge.Game.Chronicle.Skills`). Passive and action
  skills alike (decision 0052). It shows the same rows as the Character tab:
  the clean label and the level that rolls use (`TalesForge.Game.Chronicle.SkillRows`, #1028).
  Books nothing.
  """

  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.SkillRows
  alias TalesForge.Game.Chronicle.Skills

  @behaviour Grammar

  @impl true
  def grammar, do: Grammar.new("/skills", "See your skills and their levels.", [])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, _args) do
    case SkillRows.of(Skills.sheet(rows, actor)) do
      [] ->
        {:ok, [], "You have no skills yet."}

      skills ->
        {:ok, [], "Your skills: #{Enum.map_join(skills, ", ", &"#{&1.label} #{&1.effective}")}."}
    end
  end
end
