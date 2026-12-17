defmodule TalesForge.Game.Chronicle.Skills do
  @moduledoc """
  Issue #980: the skills of a character on the chronicle. One `skills` fact
  holds the skill levels and the stats that a skill check reads:
  `%{"fact" => "skills", "who" => id, "skills" => levels, "stats" => scores}`.
  The start books it for players and NPCs alike. Pure.

  `TalesForge.Game.Chronicle.SkillRows` is the one view of the levels:
  `/skills` and the Character tab both show it (#1028).
  """

  @doc """
  The `skills` fact of a character row: the `skills` column, else
  `definition["skills"]`, and the stats as `"DEX" => 14`.
  """
  @spec fact(map()) :: map()
  def fact(character) do
    definition = character.definition || %{}
    column = Map.get(character, :skills)

    %{
      "fact" => "skills",
      "who" => character.id,
      "skills" => if(column in [nil, %{}], do: definition["skills"] || %{}, else: column),
      "stats" => stats(Map.get(character, :stats), definition)
    }
  end

  defp stats(%{} = stats, _definition) when is_struct(stats),
    do: Map.new(Map.from_struct(stats), fn {k, v} -> {String.upcase(to_string(k)), v} end)

  defp stats(_none, definition), do: definition["stats"] || %{}

  @doc """
  The skill sheet of `who`: `%{"skills" => levels, "stats" => scores}` from
  its last `skills` fact, the shape that `Mechanics.effective_level/2`
  reads. Empty maps when the chronicle has no `skills` fact for `who`.
  """
  @spec sheet([map()], String.t()) :: %{String.t() => map()}
  def sheet(rows, who) do
    last =
      for(
        %{kind: "chronicle.fact", payload: %{"fact" => "skills", "who" => ^who} = fact} <- rows,
        do: fact
      )
      |> List.last(%{})

    %{"skills" => last["skills"] || %{}, "stats" => last["stats"] || %{}}
  end
end
