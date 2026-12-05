defmodule TalesForge.CharacterDrafts.Listing do
  @moduledoc "The open drafts of one owner, for the home page (`TalesForge.Tales`)."

  import Ecto.Query, only: [from: 2]

  alias TalesForge.CharacterCreation.Draft
  alias TalesForge.CharacterDrafts.StoredDraft
  alias TalesForge.CharacterDrafts.Term
  alias TalesForge.Repo

  # The home page shows five and "Show older tales" reveals the rest, so a few
  # more than that are enough.
  @max 20

  @doc """
  The owner's open drafts as `{id, draft, updated_at}`, last saved first. A row
  that no longer decodes is left out.
  """
  @spec owned(String.t()) :: [{Ecto.UUID.t(), Draft.t(), DateTime.t()}]
  def owned(owner) when is_binary(owner) do
    from(d in StoredDraft, where: d.owner == ^owner, order_by: [desc: d.updated_at], limit: @max)
    |> Repo.all()
    |> Enum.flat_map(fn %StoredDraft{} = row ->
      case Term.open(row.draft, row.adventure_id) do
        {:ok, draft} -> [{row.id, draft, row.updated_at}]
        :error -> []
      end
    end)
  end
end
