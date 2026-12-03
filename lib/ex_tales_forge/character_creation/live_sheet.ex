defmodule TalesForge.CharacterCreation.LiveSheet do
  @moduledoc """
  The numbers a creation draft stands for while the talk goes on: what
  `TalesForge.CharacterCreation.Derive` makes of its parts
  (`TalesForge.CharacterCreation.Parts`: the ids and leanings, whoever set them).
  The slip shows them, and `TalesForge.CharacterCreation.Begin` makes the
  character from the same picks, so the slip and the character agree.

  Until the people, class and origin are set: no picks and no sheet. The player's tweaks on the
  slip (`Draft.adjustments`) are part of the picks.
  """

  alias TalesForge.CharacterCreation.{Derive, Parts}

  @doc "What `Derive.character/2` needs for the draft (`Parts.picks/1`), or `nil` until its people, class and origin are set."
  @spec picks(map()) :: Derive.picks() | nil
  defdelegate picks(draft), to: Parts

  @doc "The derived character for the draft, or `nil` before the core is set (or if it is not legal)."
  @spec sheet(map()) :: map() | nil
  def sheet(draft) do
    with %{} = picks <- picks(draft),
         {:ok, sheet} <- Derive.character(draft.adventure_id, picks) do
      sheet
    else
      _ -> nil
    end
  end
end
