defmodule TalesForge.Admin.TurnDiff.Hunks do
  @moduledoc """
  Groups the lines of a turn diff (`TalesForge.Admin.TurnDiff`) into hunks,
  like `git diff` (#837, `docs/decisions/0008-turn-diff-hunks.md`).

  A hunk holds the changed lines and 3 equal lines of context before and
  after them. Two changes that are near each other share one hunk. Each run
  of the other equal lines is one `:hidden` chunk.
  """

  alias TalesForge.Admin.TurnDiff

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
