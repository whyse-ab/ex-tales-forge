defmodule TalesForge.UiManuscript do
  @moduledoc """
  Whether the play page uses the "Living Manuscript" skin
  (docs/ui-suggestions/2026-12-02-direction-c-build).

  On for everyone since 3 Dec 2026 (hobby mode: show all changes on prod).
  The `UI_MANUSCRIPT` and `UI_MANUSCRIPT_FOR` environment reads are gone; a
  leftover Fly secret is not read and does not change who sees the skin.
  """

  @doc "Whether the player with this GitHub login sees the skin. Always true."
  @spec enabled?(String.t() | nil) :: boolean()
  def enabled?(_login), do: true
end
