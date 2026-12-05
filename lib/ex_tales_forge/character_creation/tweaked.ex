defmodule TalesForge.CharacterCreation.Tweaked do
  @moduledoc """
  A creation draft with the player's tweaks on the page
  (`TalesForge.CharacterCreation.Adjustments`): its derived character and the
  steps that are parked because a later answer changed the leanings, the
  people or the class. Parked steps stay on the draft and are tried again
  on every derive. The numbers are `TalesForge.CharacterCreation.LiveSheet`'s.
  """

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.{Adjustments, Derive, Draft, LiveSheet}

  @doc """
  The draft (its tweaks net), its derived character (`nil` before
  agreement) and the parked steps.
  """
  @spec settle(Draft.t()) :: {Draft.t(), map() | nil, [Adjustments.parked()]}
  def settle(draft) do
    draft = %{draft | adjustments: Adjustments.new(draft.adjustments)}

    with %{} = picks <- LiveSheet.picks(draft),
         {:ok, sheet, parked} <- Derive.sheet(draft.adventure_id, picks) do
      {draft, sheet, parked}
    else
      _ -> {draft, nil, []}
    end
  end

  @doc "The budget of the draft after its tweaks (`Derive.budget/2`), or `nil` before the core is set."
  @spec budget(Draft.t()) :: map() | nil
  def budget(draft) do
    draft = %{draft | adjustments: Adjustments.new(draft.adjustments)}

    case LiveSheet.picks(draft) do
      %{} = picks -> Derive.budget(draft.adventure_id, picks)
      _ -> nil
    end
  end

  @doc "The range of a base and a final stat in `adventure_id` (the point-buy `min` and `max`)."
  @spec stat_range(String.t()) :: {integer(), integer()}
  def stat_range(adventure_id) do
    %{"min" => lo, "max" => hi} = CC.rules(adventure_id)["creation"]["point_buy"]
    {lo, hi}
  end
end
