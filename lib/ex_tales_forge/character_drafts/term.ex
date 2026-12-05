defmodule TalesForge.CharacterDrafts.Term do
  @moduledoc """
  A draft as it is stored (`character_drafts.draft`): an Erlang term.

  It is written with `encode/1` and read with `open/2`, which upgrades a draft
  saved before a field was added (the missing field gets its default) or with
  an old class id (`Parts.OldClass`), and
  refuses a draft of another adventure.
  """

  alias TalesForge.CharacterCreation.{Adjustments, Draft}
  alias TalesForge.CharacterCreation.Parts.{OldClass, OldSlip, Stored}

  @doc "The stored form of `draft`."
  @spec encode(Draft.t()) :: binary()
  def encode(%Draft{} = draft), do: :erlang.term_to_binary(draft)

  @doc """
  The draft stored in `bin`, upgraded, when it belongs to `adventure_id` (a
  pre-slice-6 list of tweaks becomes the net ones). Only
  terms that use existing atoms decode; a bad term gives `:error`.
  """
  @spec open(binary(), String.t()) :: {:ok, Draft.t()} | :error
  def open(bin, adventure_id) do
    # A draft stored before slice 5 names the old slip struct; this makes
    # that atom exist, so `:safe` can decode the draft.
    OldSlip.name()

    case :erlang.binary_to_term(bin, [:safe]) do
      %Draft{adventure_id: ^adventure_id} = draft -> {:ok, upgrade(draft)}
      _ -> :error
    end
  rescue
    ArgumentError -> :error
  end

  defp upgrade(%Draft{} = draft) do
    defaults = Map.from_struct(%Draft{adventure_id: draft.adventure_id, seed_key: draft.seed_key})
    draft = struct(Draft, Map.merge(defaults, Map.from_struct(draft)))
    OldClass.upgrade(Stored.upgrade(%{draft | adjustments: Adjustments.new(draft.adjustments)}))
  end
end
