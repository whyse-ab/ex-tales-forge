defmodule TalesForge.CharacterCreation.Parts.OldSlip do
  @moduledoc """
  A draft stored with the old slip (before slice 5, the conversation's `slip`
  key) brought up to the page's parts (`Parts.Stored.upgrade/1`, no
  migration). The slip's appearance becomes the Look part, its personality
  the Carry part and its line the paragraph: each as a GM part, and only where
  that part is empty. The slip only ever held what the GM sent, so a later GM
  reply may replace them; a part the player set stays the player's
  (`Parts.put/3`). The `slip` key is dropped.
  """

  alias TalesForge.CharacterCreation.Parts

  # Named here so the atom exists before `CharacterDrafts.Term.open/2`
  # decodes a stored draft with `:safe`.
  @name TalesForge.CharacterCreation.Slip
  @fields [appearance: "look", personality: "carry", line: "paragraph"]

  @doc "The old slip's struct name, still found in drafts stored before slice 5."
  @spec name() :: module()
  def name, do: @name

  @doc "`draft` with the slip's text as GM parts and no `slip` key."
  @spec upgrade(map()) :: map()
  def upgrade(%{parts: parts, conversation: %{slip: %{} = slip} = talk} = draft) do
    writes =
      for {field, key} <- @fields,
          Parts.value(parts, key) == nil,
          do: {key, Map.get(slip, field), nil}

    %{draft | parts: Parts.put_all(parts, writes, :gm), conversation: Map.delete(talk, :slip)}
  end

  def upgrade(%{conversation: %{} = talk} = draft),
    do: %{draft | conversation: Map.delete(talk, :slip)}

  def upgrade(draft), do: draft
end
