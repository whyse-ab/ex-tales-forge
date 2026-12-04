defmodule TalesForgeWeb.CreationLive.Save do
  @moduledoc """
  The write behind `TalesForgeWeb.CreationLive.Keep.store/3`: the draft goes
  to its row only over the version the page last saw (`:saved_at`,
  `TalesForge.CharacterDrafts.put/3`). When the row is newer (another tab, or
  a reconnect that wrote first), nothing is written and `creation save stale`
  is logged: the player's own change (`redo`) is made again, once, on the
  fresh row, and anything else (a late GM answer) is dropped.
  """
  require Logger

  alias TalesForge.CharacterCreation.Tweaked
  alias TalesForge.CharacterDrafts

  @typedoc "The player's change made again on a fresh draft, or `nil` for a GM answer."
  @type redo :: (map() -> {:ok, map()} | term()) | nil

  @doc """
  Saves `draft` for the page's `owner`, `draft_id` and `saved_at`. Returns
  the page's new assigns (the draft, its live numbers and parked tweaks, the
  talk, the row and its stamp): `{:saved, assigns}`, or `{:fresh, assigns}`
  with the newer row when the page was behind.
  """
  @spec put(map(), map(), redo()) :: {:saved | :fresh, keyword()}
  def put(%{owner: owner, draft_id: row, saved_at: seen} = page, draft, redo) do
    {draft, _sheet, _parked} = settled = Tweaked.settle(draft)

    case CharacterDrafts.put({owner, row}, draft, seen) do
      {:ok, id, at} ->
        {:saved, shown(page, settled) ++ [saved_at: at, draft_id: id, resume_id: nil]}

      {:stale, fresh, at} ->
        Logger.warning("creation save stale draft=#{row} redo=#{redo != nil}")
        again(%{page | saved_at: at}, fresh, redo)
    end
  end

  defp again(page, fresh, redo) do
    case redo && redo.(fresh) do
      {:ok, draft} ->
        put(page, draft, nil)

      _not_redone ->
        {:fresh, shown(page, Tweaked.settle(fresh)) ++ [saved_at: page.saved_at]}
    end
  end

  defp shown(page, {draft, sheet, parked}) do
    talk = draft.conversation || page.conversation
    [draft: draft, sheet: sheet, parked: parked, conversation: talk]
  end
end
