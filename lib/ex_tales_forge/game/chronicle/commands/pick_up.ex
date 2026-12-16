defmodule TalesForge.Game.Chronicle.Commands.PickUp do
  @moduledoc "`/pick up <item>`: the actor takes items from the ground or from an open container here (#990)."

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Checks
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Containers.Take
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
    seen = Facts.perceived(rows, actor).items
    {_want, word} = Command.typed(command, :what)

    if item in seen,
      do: take(rows, actor, {item, want}),
      else: not_seen(rows, actor, word)
  end

  defp take(rows, actor, {item, want}) do
    holder = Take.takeable(rows, actor, item)

    with :ok <- unowned(rows, actor, holder),
         {:ok, n} <- Checks.amount(rows, {item, holder, want}) do
      {:ok, Checks.move(rows, {item, n}, {holder, actor}),
       "You pick up #{Checks.what(rows, {item, n}, want)}#{from(rows, holder)}."}
    end
  end

  # A seller's stock and what another person carries are refused (#997).
  defp unowned(rows, actor, holder) do
    case Take.owner(rows, actor, holder) do
      nil ->
        :ok

      owner ->
        {:refused, "that is #{Facts.name(rows, owner)}'s; ask #{Facts.name(rows, owner)} for it"}
    end
  end

  defp from(rows, holder) do
    if Containers.container?(rows, holder),
      do: " from the #{Facts.name(rows, holder)}",
      else: ""
  end

  # An item in a closed container here is refused with the reason.
  defp not_seen(rows, actor, word) do
    case Take.closed_holder(rows, actor, word) do
      nil -> {:refused, "you see no #{word} here"}
      container -> {:refused, "the #{Facts.name(rows, container)} is closed"}
    end
  end
end
