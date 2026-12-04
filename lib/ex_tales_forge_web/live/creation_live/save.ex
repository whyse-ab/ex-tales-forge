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

  alias TalesForge.CharacterCreation.{Draft, Tweaked}
  alias TalesForge.CharacterDrafts
  alias TalesForgeWeb.CreationLive.Shown

  @typedoc "The player's change made again on a fresh draft, or `nil` for a GM answer."
  @type redo :: (Draft.t() -> {:ok, Draft.t()} | term()) | nil

  # How many times the player's change is made again on a fresh row.
  @redos 2

  @doc """
  Saves `draft` for the page's `owner`, `draft_id` and `saved_at`. Returns
  the page's new assigns (the draft, its live numbers and parked tweaks, the
  talk, the row and its stamp): `{:saved, assigns}`; `{:fresh, assigns}` with
  the newer row when a GM answer was behind; or `{:unsaved, assigns}` with the
  newer row when the player's change could not be saved.
  """
  @spec put(map(), Draft.t(), redo()) :: {:saved | :fresh | :unsaved, keyword()}
  def put(page, draft, redo), do: write(page, draft, redo && {redo, @redos})

  defp write(%{owner: owner, draft_id: row, saved_at: seen} = page, draft, retry) do
    {draft, _sheet, _parked} = settled = Tweaked.settle(draft)

    case CharacterDrafts.put({owner, row}, draft, seen) do
      {:ok, id, at} ->
        {:saved, Shown.of(page, settled) ++ [saved_at: at, draft_id: id, resume_id: nil]}

      {:stale, fresh, at} ->
        Logger.warning("creation save stale draft=#{row} redo=#{retry != nil}")
        again(%{page | saved_at: at}, fresh, retry)
    end
  end

  defp again(page, fresh, nil), do: {:fresh, Shown.fresh(page, fresh)}
  defp again(page, fresh, {_redo, 0}), do: {:unsaved, Shown.fresh(page, fresh)}

  defp again(page, fresh, {redo, left}) do
    case redo.(fresh) do
      {:ok, draft} -> write(page, draft, {redo, left - 1})
      _refused -> {:unsaved, Shown.fresh(page, fresh)}
    end
  end
end
