defmodule TalesForge.VisualStyle do
  @moduledoc """
  The locked-in style line and pre-industrial era guard of all visual prompts
  (decisions 0090 and 0092). Character, scene and place prompts read them here,
  so they stay the same.
  """

  @doc "The shared style line."
  @spec style() :: String.t()
  def style,
    do:
      "Grounded adult heroic fantasy, realistic oil-and-ink book-plate illustration with subtle matte brushwork and natural chiaroscuro, not cartoonish, not a modern photograph."

  @doc "The shared pre-industrial era guard of scene and place prompts."
  @spec scene_era() :: String.t()
  def scene_era,
    do:
      "Pre-industrial medieval-fantasy setting and attire: collarless laced or belted wool cloaks, surcoats, and tunics, and flat-soled turned-leather boots; light only from candlelight, hearth firelight, or iron lanterns; strictly no modern clothing, notched lapels, modern collars, zippers, chunky treaded combat soles, modern factory-made boots, electric or shaded lamps, or modern props."
end
