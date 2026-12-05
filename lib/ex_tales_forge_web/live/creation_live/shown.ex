defmodule TalesForgeWeb.CreationLive.Shown do
  @moduledoc """
  The creation page's assigns for a draft, as `TalesForgeWeb.CreationLive.Save`
  hands them to `TalesForgeWeb.CreationLive.Keep`: the draft, its live numbers
  and parked tweaks (`TalesForge.CharacterCreation.Tweaked`), the talk, and
  the stamp of the row it came from.
  """
  alias TalesForge.CharacterCreation.{Points, Tweaked}
  alias TalesForge.CharacterDrafts

  @doc "The assigns for a draft that `Tweaked.settle/1` gave (`{draft, sheet, parked}`)."
  @spec of(map(), {map(), map() | nil, list()}) :: keyword()
  def of(page, {draft, sheet, parked}) do
    talk = draft.conversation || page.conversation

    [
      draft: draft,
      sheet: sheet,
      parked: parked,
      budget: Points.of(draft),
      conversation: talk
    ]
  end

  @doc "The assigns for the fresh row `fresh`, with the page's own stamp."
  @spec fresh(map(), TalesForge.CharacterCreation.Draft.t()) :: keyword()
  def fresh(page, fresh), do: of(page, Tweaked.settle(fresh)) ++ [saved_at: page.saved_at]

  @doc "The page's row as it is now, as assigns, or `:error` when it is gone."
  @spec latest(map()) :: {:ok, keyword()} | :error
  def latest(%{owner: owner, draft_id: row, draft: %{adventure_id: adventure}} = page) do
    with {:ok, draft, at} <- CharacterDrafts.fetch_stamped(owner, row, adventure) do
      {:ok, of(page, Tweaked.settle(draft)) ++ [saved_at: at]}
    end
  end
end
