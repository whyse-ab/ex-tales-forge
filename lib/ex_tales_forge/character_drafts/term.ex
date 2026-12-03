defmodule TalesForge.CharacterDrafts.Term do
  @moduledoc """
  A draft as it is stored (`character_drafts.draft`): an Erlang term.

  It is written with `encode/1` and read with `open/2`, which upgrades a draft
  saved before a field was added (the missing field gets its default) and
  refuses a draft of another adventure. `dead?/1` says whether a draft is
  finished without a character: a talk that closed without agreement.
  """

  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterCreation.Draft

  @doc "The stored form of `draft`."
  @spec encode(Draft.t()) :: binary()
  def encode(%Draft{} = draft), do: :erlang.term_to_binary(draft)

  @doc """
  The draft stored in `bin`, upgraded, when it belongs to `adventure_id`. Only
  terms that use existing atoms decode; a bad term gives `:error`.
  """
  @spec open(binary(), String.t()) :: {:ok, Draft.t()} | :error
  def open(bin, adventure_id) do
    case :erlang.binary_to_term(bin, [:safe]) do
      %Draft{adventure_id: ^adventure_id} = draft -> {:ok, upgrade(draft)}
      _ -> :error
    end
  rescue
    ArgumentError -> :error
  end

  @doc "True for a talk that closed without agreement (it only offers \"Begin again\")."
  @spec dead?(Draft.t()) :: boolean()
  def dead?(%Draft{conversation: %Conversation{agreed: nil} = talk}),
    do: Conversation.closed?(talk)

  def dead?(%Draft{}), do: false

  defp upgrade(%Draft{} = draft) do
    defaults = Map.from_struct(%Draft{adventure_id: draft.adventure_id, seed_key: draft.seed_key})
    struct(Draft, Map.merge(defaults, Map.from_struct(draft)))
  end
end
