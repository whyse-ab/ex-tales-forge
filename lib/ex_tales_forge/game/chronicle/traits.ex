defmodule TalesForge.Game.Chronicle.Traits do
  @moduledoc """
  Issue #1010: the occupation and the social traits of a person on the
  chronicle. One `traits` fact holds them:
  `%{"fact" => "traits", "who" => id, "occupation" => text,
  "extraversion" => n, "agreeableness" => n}`. The start books it for
  players and NPCs alike, from the character definition. Words to the room
  read it to choose who answers (`Commands.Listener.answerer/3`). Pure.
  """

  alias TalesForge.Game.Chronicle.Facts

  @doc """
  The `traits` fact of the character `id` with the definition `definition`:
  the occupation of its `derive` block, and the extraversion and the
  agreeableness of its `ocean` (else of `motivations.personality_traits`).
  """
  @spec fact(String.t(), map()) :: map()
  def fact(id, definition) do
    ocean =
      definition["ocean"] || get_in(definition, ["motivations", "personality_traits"]) || %{}

    %{
      "fact" => "traits",
      "who" => id,
      "occupation" => get_in(definition, ["derive", "occupation"]),
      "extraversion" => ocean["extraversion"],
      "agreeableness" => ocean["agreeableness"]
    }
  end

  @doc "The last `traits` fact of the person `who` on `rows`, or an empty map."
  @spec of([Facts.row()], String.t()) :: map()
  def of(rows, who),
    do: rows |> Facts.facts("traits") |> Enum.filter(&(&1["who"] == who)) |> List.last(%{})
end
