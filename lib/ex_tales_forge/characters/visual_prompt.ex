defmodule TalesForge.Characters.VisualPrompt do
  @moduledoc """
  Builds the image prompt of a character turnaround sheet from the character
  data (decision 0088). It works on an adventure character map, a player character map and
  a `TalesForge.Characters.GameCharacter`.

  The character data is the one source. A blank or missing visual field gives
  `{:error, {:missing_visual_fields, fields}}`, so an incomplete file is seen at once.
  """

  alias TalesForge.VisualStyle

  @required ["race", "appearance", "role", "demeanor/mood"]

  @attire "Pre-industrial medieval-fantasy clothing: hand-stitched linen, roughspun wool, leather, collarless laced or belted wool cloaks, surcoats, and tunics, ties, forged buckles, and flat-soled turned-leather boots; strictly no modern clothing, notched lapels, modern collars, zippers, chunky treaded combat soles, or modern factory-made boots."

  @doc "The shared style line of all visual prompts (`TalesForge.VisualStyle`)."
  @spec style() :: String.t()
  defdelegate style, to: VisualStyle

  @doc "The shared pre-industrial era guard of scene and place prompts."
  @spec scene_era() :: String.t()
  defdelegate scene_era, to: VisualStyle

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

    case Enum.reject(@required, &present?(fields[&1])) do
      [] -> {:ok, prompt(fields)}
      missing -> {:error, {:missing_visual_fields, missing}}
    end
  end

  @doc """
  The scene prompt: the caller's `description`, then the shared style and era guard.

      iex> TalesForge.Characters.VisualPrompt.scene("Elin at the inn door") =~ "Elin at the inn door"
      true
  """
  @spec scene(String.t()) :: String.t()
  def scene(description), do: "#{String.trim(description)} #{style()} #{scene_era()}"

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
      style(),
      @attire,
      "#{race_cue(String.downcase(f["race"]))}Appearance: #{String.trim(f["appearance"])}",
      "Demeanor: #{f["demeanor/mood"]}.",
      "Clean face; #{gear(f["conscientiousness"])}.",
      "Three distinct full-body views side by side, the same character and clothes in each: left: straight-on front view; center: 45-degree three-quarter view; right: full side profile.",
      "The character stands alone on empty ground with only their clothes and personal items; no furniture, tables, counters, walls, or background props.",
      "Hard directional light. Plain neutral grey background. Image only, without text or labels."
    ]
    |> Enum.join(" ")
  end

  defp race_cue("dwarf"),
    do: "Dwarf build: short, stocky and broad, seldom above 1.5 m; dwarf women have beards. "

  defp race_cue("elf"), do: "Elf build: tall and slender, seldom below 1.75 m. "
  defp race_cue(_race), do: ""

  defp gear(c) when is_integer(c) and c >= 7, do: "clothes and gear well kept, clean and mended"
  defp gear(c) when is_integer(c) and c <= 3, do: "clothes and gear worn, stained and patched"
  defp gear(_c), do: "clothes and gear show honest daily wear"

  defp conscientiousness(c) do
    [["ocean"], ["motivations", "personality_traits"], ["psyche", "ocean"]]
    |> Enum.find_value(&get_in(c, &1 ++ ["conscientiousness"]))
  end

  defp first(values), do: Enum.find(values, &present?/1)

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_value), do: false

  defp stringify(%_{} = struct), do: struct |> Map.from_struct() |> stringify()

  defp stringify(map) when is_map(map),
    do: Map.new(map, fn {k, v} -> {to_string(k), stringify(v)} end)

  defp stringify(value), do: value
end
