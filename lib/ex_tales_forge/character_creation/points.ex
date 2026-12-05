defmodule TalesForge.CharacterCreation.Points do
  @moduledoc """
  The points left of a creation draft after the player's raises and lowers,
  and what each stat's + and − may do now (`TalesForge.CharacterCreation.Derive.Budget`).
  """

  alias TalesForge.CharacterCreation.{Adjustments, Derive, Draft, LiveSheet}

  @doc "The budget of `draft` after its tweaks, or `nil` before the core is set."
  @spec of(Draft.t()) :: Derive.Budget.t() | nil
  def of(draft) do
    draft = %{draft | adjustments: Adjustments.new(draft.adjustments)}

    case LiveSheet.picks(draft) do
      %{} = picks -> Derive.budget(draft.adventure_id, picks)
      _ -> nil
    end
  end
end
