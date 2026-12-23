defmodule TalesForge.Game.Chronicle.Commands.Say do
  @moduledoc """
  `/say <words> [to <person>]` (#964, decision 0046): the actor says the
  words to a person here. The engine books one `said` fact (`speaker`,
  `listener`, `words`) and uses one tick. The listener answers in a turn,
  as for `/ask`.

  The words keep the case and the punctuation as typed. The person is the
  text after the last "to" when it names a person; else all the text is
  words ("Welcome to the inn"). With no person named, the words go to the
  room (#1010, decision 0061). `Commands.Listener` gives the listener, or
  the refusal.

  A price question to a seller also books the seller's offer, after the
  `said` fact (#989, decision 0053, `Commands.PriceQuestion`). Words with the
  name of the actor book `knows` for the listener (`Commands.Introduced`,
  #1204). Nothing moves.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Commands.Introduced
  alias TalesForge.Game.Chronicle.Commands.Listener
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
  def run(rows, actor, %Command{words: words} = command) do
    case Listener.of(rows, command) do
      {:ok, person} -> said(rows, actor, {words, person, Facts.name(rows, person)})
      {:room, person} -> said(rows, actor, {words, person, "the room"})
      {:refused, _reason} = refused -> refused
    end
  end

  defp said(rows, actor, {words, listener, to}) do
    fact = %{"fact" => "said", "speaker" => actor, "listener" => listener, "words" => words}
    {offer, offered} = PriceQuestion.book(rows, fact)

    {:said, [fact | offer] ++ Introduced.book(rows, fact),
     "You say to #{to}: \"#{words}\"#{offered}"}
  end
end
