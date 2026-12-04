defmodule TalesForge.CharacterCreation.Tweaked do
  @moduledoc """
  A creation draft with the player's tweaks on the page
  (`TalesForge.CharacterCreation.Adjustments`) kept honest: after a later
  accept changed the leanings, the people or the class, only the tweaks that
  still hold stay on the draft, in order, and the caller learns which were
  dropped. The numbers are `TalesForge.CharacterCreation.LiveSheet`'s.
  """

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.{Adjustments, Derive, LiveSheet}

  @doc """
  The draft with only the tweaks that still hold, its derived character
  (`nil` before agreement) and the tweaks that were dropped.
  """
  @spec settle(map()) :: {map(), map() | nil, [Adjustments.t()]}
  def settle(draft) do
    with %{} = picks <- LiveSheet.picks(draft),
         {:ok, sheet, dropped} <- Derive.sheet(draft.adventure_id, picks) do
      {%{draft | adjustments: Adjustments.without(picks.adjustments, dropped)}, sheet, dropped}
    else
      _ -> {draft, nil, []}
    end
  end

  @doc "The range of a final stat in `adventure_id` (the point-buy `min` and `max`)."
  @spec stat_range(String.t()) :: {integer(), integer()}
  def stat_range(adventure_id) do
    %{"min" => lo, "max" => hi} = CC.rules(adventure_id)["creation"]["point_buy"]
    {lo, hi}
  end
end
