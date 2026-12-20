defmodule TalesForge.Characters.VisualPrompt do
  @moduledoc """
  Builds the image prompt of a character turnaround sheet from the character
  data (decision 0088). It works on an adventure character map, a player character map and
  a `TalesForge.Characters.GameCharacter`.

  The character data is the one source. A blank or missing visual field gives
  `{:error, {:missing_visual_fields, fields}}`, so an incomplete file is seen at once.
  """

  @required ["race", "appearance", "role", "demeanor/mood"]

  @doc "The visual fields that a character must have."
  @spec required_fields() :: [String.t()]
  def required_fields, do: @required

  @doc """
  The turnaround prompt of `character`, or the missing visual fields.

      iex> {:error, {:missing_visual_fields, missing}} = TalesForge.Characters.VisualPrompt.turnaround(%{"race" => "elf"})
      iex> missing
      ["appearance", "role", "demeanor/mood"]
  """
  @spec turnaround(map() | struct()) ::
          {:ok, String.t()} | {:error, {:missing_visual_fields, [String.t()]}}
  def turnaround(character) do
    fields = fields(stringify(character))

    case Enum.filter(@required, &blank?(fields[&1])) do
      [] -> {:ok, prompt(fields)}
      missing -> {:error, {:missing_visual_fields, missing}}
    end
  end

  defp fields(c) do
    %{
      "name" => c["name"] || c["id"],
      "race" => c["race"],
      "appearance" => c["appearance"],
      "role" => first([c["role"], c["class"]]),
      "demeanor/mood" => first([c["demeanor"], c["mood"], get_in(c, ["motivations", "mood"])]),
      "conscientiousness" => conscientiousness(c)
    }
  end

  defp prompt(f) do
    [
      "Character turnaround sheet of #{f["name"]}, a #{f["race"]} #{f["role"]}.",
      "Grounded adult heroic fantasy, realistic.",
      race_cue(String.downcase(f["race"])),
      "Appearance: #{String.trim(f["appearance"])}",
      "Demeanor: #{f["demeanor/mood"]}.",
      "Clean face; #{gear(f["conscientiousness"])}.",
      "Three distinct full-body views side by side, the same character and clothes in each: left: straight-on front view; center: 45-degree three-quarter view; right: full side profile.",
      "The character stands alone on empty ground with only their clothes and personal items; no furniture, tables, counters, walls, or background props.",
      "Hard directional light. Plain neutral grey background. Image only, without text or labels."
    ]
    |> Enum.reject(&(&1 == ""))
    |> Enum.join(" ")
  end

  defp race_cue("dwarf"),
    do: "Dwarf build: short, stocky and broad, seldom above 1.5 m; dwarf women have beards."

  defp race_cue("elf"), do: "Elf build: tall and slender, seldom below 1.75 m."
  defp race_cue(_race), do: ""

  defp gear(c) when is_integer(c) and c >= 7, do: "clothes and gear well kept, clean and mended"
  defp gear(c) when is_integer(c) and c <= 3, do: "clothes and gear worn, stained and patched"
  defp gear(_c), do: "clothes and gear show honest daily wear"

  defp conscientiousness(c) do
    [c["ocean"], get_in(c, ["motivations", "personality_traits"]), get_in(c, ["psyche", "ocean"])]
    |> Enum.find_value(&(is_map(&1) && &1["conscientiousness"]))
  end

  defp first(values), do: Enum.find(values, &(not blank?(&1)))

  defp blank?(value), do: not is_binary(value) or String.trim(value) == ""

  defp stringify(%_{} = struct), do: struct |> Map.from_struct() |> stringify()

  defp stringify(map) when is_map(map),
    do: Map.new(map, fn {k, v} -> {to_string(k), stringify(v)} end)

  defp stringify(value), do: value
end
