defmodule TalesForge.Game.Chronicle.Commands.Say do
  @moduledoc """
  `/say <words> [to <person>]` (#964, decision 0046): the actor says the
  words to a person here. The engine books one `said` fact (`speaker`,
  `listener`, `words`) and uses one tick. The listener answers in a turn,
  as for `/ask`.

  The words keep the case and the punctuation as typed. The person is the
  text after the last "to" when it names a person; else all the text is
  words ("Welcome to the inn"). With no person named, the listener is the
  one other person here. With more people here, or nobody, the engine
  refuses. A person who is not here is refused too.

  A price question to a seller also books the seller's offer, after the
  `said` fact (#989, decision 0053, `Commands.PriceQuestion`). Nothing moves.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Commands.PriceQuestion
  alias TalesForge.Game.Chronicle.Facts

  @behaviour Grammar

  @impl true
  def grammar,
    do:
      Grammar.new("/say", "Say something to a person here.", [
        Grammar.arg(:words, :words),
        Grammar.arg(:person, :person, prep: "to", optional: true)
      ])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, %Command{} = command) do
    case listener(rows, command) do
      {:ok, person} -> said(rows, actor, {command.words, person})
      {:refused, _reason} = refused -> refused
    end
  end

  @doc """
  The listener of the `/say` `command` on `rows`: `{:ok, person}`, or a
  refusal. The listener is `who` when that person is here. With no `who`,
  it is the one other person here.
  """
  @spec listener([Facts.row()], Command.t()) :: {:ok, String.t()} | {:refused, String.t()}
  def listener(rows, %Command{actor: actor, who: who} = command) do
    here = Facts.perceived(rows, actor).people

    cond do
      who == nil -> alone(rows, here)
      who in here -> {:ok, who}
      who in Facts.people(rows) -> {:refused, "you see no #{Facts.word(rows, who)} here"}
      true -> {:refused, "you see no #{Command.typed(command, :who)} here"}
    end
  end

  defp alone(_rows, [one]), do: {:ok, one}
  defp alone(_rows, []), do: {:refused, "nobody here hears you"}

  defp alone(rows, many),
    do: {:refused, "say who you speak to: #{Enum.map_join(many, " or ", &Facts.name(rows, &1))}"}

  defp said(rows, actor, {words, listener}) do
    fact = %{"fact" => "said", "speaker" => actor, "listener" => listener, "words" => words}
    {offer, offered} = PriceQuestion.book(rows, fact)
    {:said, [fact | offer], "You say to #{Facts.name(rows, listener)}: \"#{words}\"#{offered}"}
  end
end
