defmodule TalesForge.CharacterCreation.LiveSheet do
  @moduledoc """
  The numbers a creation draft stands for while the talk goes on: what
  `TalesForge.CharacterCreation.Derive` makes of the agreed ids and leanings.
  The slip shows them, and `TalesForge.CharacterCreation.Begin` makes the
  character from the same picks, so the slip and the character agree.

  Nothing is agreed yet: no picks and no sheet. The player's tweaks on the
  slip (`Draft.adjustments`) are part of the picks.
  """

  alias TalesForge.CharacterCreation.Derive

  @doc "What `Derive.character/2` needs for the draft, or `nil` before the GM has agreed."
  @spec picks(map()) :: Derive.picks() | nil
  def picks(%{conversation: %{agreed: %{} = agreed}} = draft) do
    %{
      people: agreed.people_id,
      class: agreed.class_id,
      origin: agreed.origin_id,
      name: agreed.name,
      seed_key: draft.seed_key,
      leanings: Map.get(agreed, :leanings) || %{},
      adjustments: Map.get(draft, :adjustments) || []
    }
  end

  def picks(_draft), do: nil

  @doc "The derived character for the draft, or `nil` before agreement (or if it is not legal)."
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
