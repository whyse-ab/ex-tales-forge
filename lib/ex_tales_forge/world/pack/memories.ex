defmodule TalesForge.World.Pack.Memories do
  @moduledoc """
  The `starting_memories` of an adventure's `adventure.md` (#1108): what the
  player character remembers at the start. Each line of the list is
  `Title: text`; the first `": "` splits them.
  """

  @doc """
  The memories of the frontmatter list `lines`, each with a title and a text.

      iex> TalesForge.World.Pack.Memories.parse(["Old Rook: A teamster. Pay: board."])
      [%{"title" => "Old Rook", "text" => "A teamster. Pay: board."}]
      iex> TalesForge.World.Pack.Memories.parse(nil)
      []
  """
  @spec parse([String.t()] | nil) :: [%{String.t() => String.t()}]
  def parse(lines) do
    for line <- List.wrap(lines),
        [title, text] <- [String.split(line, ": ", parts: 2)],
        do: %{"title" => title, "text" => text}
  end
end
