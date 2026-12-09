defmodule TalesForge.Admin.TurnDiff do
  @moduledoc """
  The line diff of one turn-view section against the same section of the
  previous turn (card A1b-UI, #829).

  The diff uses `List.myers_difference/2` on lists of lines. A section that
  this turn does not store gives plain content. A section that the previous
  turn does not store also gives plain content, with a note
  (`docs/decisions/0006-turn-view-diff.md`).
  """

  @typedoc "One line of a diff: equal, removed or added."
  @type line :: {:eq | :del | :ins, String.t()}

  @typedoc "Plain content (with the reason for a note, or nil) or the lines of a diff."
  @type t :: {:plain, nil | :no_previous_turn | :no_previous_data} | {:diff, [line()]}

  @doc """
  Compares the text `current` with `previous`. `previous` is `:no_turn` when
  there is no previous turn, and nil when the previous turn has no stored data.
  """
  @spec compare(String.t() | nil | :no_turn, String.t() | nil) :: t()
  def compare(_previous, nil), do: {:plain, nil}
  def compare(:no_turn, _current), do: {:plain, :no_previous_turn}
  def compare(nil, _current), do: {:plain, :no_previous_data}

  def compare(previous, current) do
    lines =
      for {op, chunk} <- List.myers_difference(split(previous), split(current)),
          line <- chunk,
          do: {op, line}

    {:diff, lines}
  end

  defp split(text), do: String.split(text, "\n")
end
