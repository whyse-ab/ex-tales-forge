defmodule TalesForge.Game.Chronicle.SkillRows do
  @moduledoc """
  Issue #1028: the one view of the skills of a character. `/skills` and the
  Character tab both show these rows, so they show the same labels and
  levels. Pure.
  """

  alias TalesForge.Game.Rules.Mechanics

  @typedoc "One trained skill: the key, the clean label, the trained level and the level that rolls use."
  @type row :: %{
          skill: String.t(),
          label: String.t(),
          raw: pos_integer(),
          effective: non_neg_integer()
        }

  @doc """
  The trained skills of a sheet or character, by name: the label, the
  trained level (`raw`) and the level that rolls use (`effective`, with the
  stat bonus; `Mechanics.effective_level/2`).

      iex> TalesForge.Game.Chronicle.SkillRows.of(%{"stats" => %{"DEX" => 10}, "skills" => %{"stealth" => 5, "melee_combat" => 0}})
      [%{skill: "stealth", label: "Stealth", raw: 5, effective: 5}]
  """
  @spec of(map()) :: [row()]
  def of(%{"skills" => skills} = sheet) when is_map(skills) do
    for {skill, level} <- Enum.sort(skills), is_integer(level) and level > 0 do
      %{
        skill: skill,
        label: skill |> String.replace("_", " ") |> String.capitalize(),
        raw: level,
        effective: Mechanics.effective_level(sheet, skill)
      }
    end
  end

  def of(_sheet), do: []
end
