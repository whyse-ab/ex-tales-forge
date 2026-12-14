defmodule TalesForge.Ops.Admin.TurnDiff do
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

defmodule TalesForge.Ops.Admin.TurnDiff.Hunks do
  @moduledoc """
  Groups the lines of a turn diff (`TalesForge.Ops.Admin.TurnDiff`) into hunks,
  like `git diff` (#837, `docs/decisions/0008-turn-diff-hunks.md`).

  A hunk holds the changed lines and 3 equal lines of context before and
  after them. Two changes that are near each other share one hunk. Each run
  of the other equal lines is one `:hidden` chunk.
  """

  alias TalesForge.Ops.Admin.TurnDiff

  # The lines of context around each change. git uses 3 too. Change it here only.
  @context 3

  @typedoc "Lines that the diff shows, or equal lines that it hides behind one row."
  @type chunk :: {:hunk | :hidden, [TurnDiff.line()]}

  @doc """
  The hunks and hidden chunks of the diff `lines`, in order, or `:unchanged`
  when no line changed. Option: `context:` (default #{@context}).
  """
  @spec build([TurnDiff.line()], keyword()) :: [chunk()] | :unchanged
  def build(lines, opts \\ []) do
    indexed = Enum.with_index(lines)

    case for({{op, _line}, i} <- indexed, op != :eq, do: i) do
      [] -> :unchanged
      changed -> chunks(indexed, shown(changed, Keyword.get(opts, :context, @context)))
    end
  end

  # The indexes of the lines that a hunk shows.
  defp shown(changed, context) do
    MapSet.new(for i <- changed, j <- (i - context)..(i + context)//1, do: j)
  end

  defp chunks(indexed, shown) do
    indexed
    |> Enum.chunk_by(fn {_line, i} -> MapSet.member?(shown, i) end)
    |> Enum.map(&chunk(&1, shown))
  end

  defp chunk([{_line, i} | _rest] = chunk, shown) do
    kind = if MapSet.member?(shown, i), do: :hunk, else: :hidden
    {kind, Enum.map(chunk, &elem(&1, 0))}
  end
end
