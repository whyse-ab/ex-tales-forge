defmodule TalesForge.CharacterCreation.Parts.Stored do
  @moduledoc """
  A stored draft brought up to this version's parts
  (`TalesForge.CharacterDrafts.Term`, no migration):

  * a draft saved before parts existed gets its GM agreement (the
    conversation's old `agreed` key, which is dropped) as GM parts, its
    people, class and origin and paragraph included;
  * a part saved as a plain map (#729) becomes a `Parts.Part`;
  * a draft saved with the old slip gets its text as GM parts
    (`Parts.OldSlip`).
  """

  alias TalesForge.CharacterCreation.Parts
  alias TalesForge.CharacterCreation.Parts.{OldCore, OldSlip, Part}

  @doc "`draft` with its parts as this version keeps them."
  @spec upgrade(map()) :: map()
  def upgrade(%{parts: parts, conversation: %{} = talk} = draft) do
    {agreed, talk} = Map.pop(talk, :agreed)
    parts = Map.new(parts, fn {key, part} -> {key, Part.from(part)} end)
    OldSlip.upgrade(%{draft | parts: from_agreed(parts, agreed), conversation: talk})
  end

  def upgrade(draft), do: draft

  defp from_agreed(parts, %{} = agreed) when parts == %{},
    do: Parts.put_all(%{}, OldCore.writes(agreed) ++ Parts.writes(agreed), :gm)

  defp from_agreed(parts, _agreed), do: parts
end
