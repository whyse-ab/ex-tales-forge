defmodule TalesForge.Game.Chronicle.Commands.Pick do
  @moduledoc """
  `/pick` (#980, decision 0052): the actor picks the lock of the smart
  object here that offers `/pick` (`TalesForge.Game.Chronicle.Objects`).
  It takes no argument, so it does not clash with `/pick up <item>`.

  The engine rolls one d20 check of the skill (`Mechanics.effective_level/2`
  less the difficulty, then `Mechanics.resolve_check/3`), with no learning
  points. A success unlocks and opens the object: it books `unlocked` and
  `open`. Any other outcome leaves it locked. The `check` fact books the
  roll, so a replay gives the same result. The GM narrates the reply line.
  """

  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Objects
  alias TalesForge.Game.Chronicle.Skills
  alias TalesForge.Game.Rules.Mechanics

  @behaviour Grammar

  @impl true
  def grammar,
    do:
      Map.put(
        Grammar.new("/pick", "Pick the lock of a locked thing here.", []),
        :needs,
        :object
      )

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, _args) do
    with {:ok, id, object} <- Objects.offer(rows, actor, "/pick") do
      sheet = Skills.sheet(rows, actor)
      effective = Mechanics.effective_level(sheet, object.skill) - object.difficulty
      roll = :rand.uniform(20)
      outcome = Mechanics.resolve_check(roll, effective, Mechanics.raw_level(sheet, object.skill))

      check = %{
        "fact" => "check",
        "who" => actor,
        "thing" => id,
        "skill" => object.skill,
        "roll" => roll,
        "effective" => effective,
        "outcome" => outcome
      }

      roll_text = "roll #{roll} vs #{object.skill} #{effective}: #{outcome}"
      name = Facts.name(rows, id)

      if outcome == "success",
        do:
          {:ok, [check, state("unlocked", id), state("open", id)],
           "You pick the lock of the #{name} (#{roll_text}). The #{name} is open."},
        else: {:ok, [check], "The lock of the #{name} holds (#{roll_text})."}
    end
  end

  defp state(fact, id), do: %{"fact" => fact, "thing" => id}
end
