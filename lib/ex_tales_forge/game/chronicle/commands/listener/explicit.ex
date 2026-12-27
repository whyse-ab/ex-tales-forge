defmodule TalesForge.Game.Chronicle.Commands.Listener.Explicit do
  @moduledoc """
  Explicit character match in free-text `/say` words (#1309). Pure.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Epithet
  alias TalesForge.Game.Chronicle.Commands.Named
  alias TalesForge.Game.Chronicle.Facts

  @spec of([Facts.row()], Command.t(), [String.t()]) :: String.t() | nil
  def of(_rows, _command, []), do: nil

  def of(rows, %Command{words: words} = command, characters) do
    if Command.slash?(command),
      do: nil,
      else: Epithet.addressed(rows, characters, words) || Named.of(rows, characters, words)
  end
end
