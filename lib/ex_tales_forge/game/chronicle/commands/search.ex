defmodule TalesForge.Game.Chronicle.Commands.Search do
  @moduledoc """
  `/search [spot or method]` (#1305): the actor searches the current place
  for hidden containers and items (`TalesForge.Game.Chronicle.Observe`).
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Observe

  @behaviour Grammar

  @impl true
  def grammar,
    do:
      Grammar.new("/search", "Search the place for hidden things, or a spot you name.", [
        Grammar.arg(:spot, :words, optional: true)
      ])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, %Command{} = command) do
    words = command.words

    if broad_text?(command, words),
      do: Observe.search(rows, actor, nil),
      else: Observe.search(rows, actor, words)
  end

  defp broad_text?(%Command{input: "/" <> _}, _words), do: false
  defp broad_text?(_command, words), do: not (is_binary(words) and Observe.targeted?(words))
end
