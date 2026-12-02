defmodule TalesForge.UiManuscript do
  @moduledoc """
  The per-player switch of the "Living Manuscript" skin of the play page
  (docs/ui-suggestions/2026-12-02-direction-c-build).

  A player gets the skin when the environment variable `UI_MANUSCRIPT` is on
  (`on`, `true` or `1`: everyone, the later default flip) or when their GitHub
  login is in the comma-separated `UI_MANUSCRIPT_FOR` (case-insensitive,
  spaces ignored). Both default to off. The skin is a restyle only: a CSS class
  on the page, no data and no other markup. Nothing is stored: the login is the
  one the signed-in session already carries, so no schema change is needed.
  """

  @doc """
  Whether the player with this GitHub login sees the skin. A player without a
  login is on only when `UI_MANUSCRIPT` is on.
  """
  @spec enabled?(String.t() | nil) :: boolean()
  def enabled?(login) do
    System.get_env("UI_MANUSCRIPT", "off") in ~w(on true 1) or
      listed?(login, System.get_env("UI_MANUSCRIPT_FOR", ""))
  end

  defp listed?(login, _list) when login in [nil, ""], do: false

  defp listed?(login, list) do
    wanted = String.downcase(login)

    list
    |> String.split(",", trim: true)
    |> Enum.any?(&(&1 |> String.trim() |> String.downcase() == wanted))
  end
end
