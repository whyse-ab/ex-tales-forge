defmodule TalesForge.Game.Chronicle.Commands.PickUp do
  @moduledoc """
  `/pick up <item>`: the actor takes items from the ground or from an open
  container here (#990, #1172).
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Commands.PickUp.Many
  alias TalesForge.Game.Chronicle.Facts

  @behaviour Grammar

  @impl true
  def grammar,
    do:
      Grammar.new("/pick up", "Pick up an item from the ground or an open container here.", [
        Grammar.arg(:item, :count_and_item)
      ])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, %Command{what: {want, item}} = command) do
    seen = Facts.perceived(rows, actor)
    {_want, word} = Command.typed(command, :what)

    if item in seen.items,
      do: Many.take_one(rows, actor, {item, want}),
      else: Many.run(rows, {actor, seen}, {word, want})
  end
end
