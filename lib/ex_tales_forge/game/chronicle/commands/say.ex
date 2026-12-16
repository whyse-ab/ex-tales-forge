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

  A price question to a listener who sells goods opens the listener's offer
  in the same command (#989, decision 0053, `Commands.PriceQuestion`): the
  engine books an `offer` fact after the `said` fact, at the stock price.
  Nothing moves.
  """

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
  def run(rows, actor, %{words: text}) do
    here = Facts.perceived(rows, actor).people

    case {addressed(rows, text), here} do
      {{words, person}, _here} ->
        if person in here, do: said(rows, actor, {words, person}), else: absent(rows, person)

      {nil, [one]} ->
        said(rows, actor, {text, one})

      {nil, []} ->
        {:refused, "nobody here hears you"}

      {nil, many} ->
        {:refused, "say who you speak to: #{Enum.map_join(many, " or ", &Facts.name(rows, &1))}"}
    end
  end

  @doc """
  The `/say` command for the line `command` that the free-text read built
  (`TalesForge.Game.Chronicle.Talk.Read`), with the speaker's own `text` as
  the words: `/say to brenna` becomes `/say Good evening, mam to brenna`, and
  `/say` becomes `/say Good evening, mam`. Any other command stays as it is.
  """
  @spec with_words(String.t(), String.t()) :: String.t()
  def with_words("/say", text), do: "/say #{String.trim(text)}"
  def with_words("/say to " <> person, text), do: "/say #{String.trim(text)} to #{person}"
  def with_words(command, _text), do: command

  # The words and the person of "<words> to <person>", split at the last
  # "to", when the text after it names a person of the chronicle.
  defp addressed(rows, text) do
    with [_, words, word] <- Regex.run(~r/^(.+)\s+to\s+(\S.*)$/isu, String.trim(text)),
         person when is_binary(person) <- person(rows, String.downcase(String.trim(word))) do
      {String.trim(words), person}
    else
      _words_only -> nil
    end
  end

  # The person that `word` names: its id, its name or its first name ("brenna").
  defp person(rows, word) do
    Enum.find(Facts.people(rows), fn id ->
      name = Facts.word(rows, id)
      word in [id, name, hd(String.split(name))]
    end)
  end

  defp absent(rows, person), do: {:refused, "you see no #{Facts.word(rows, person)} here"}

  defp said(rows, actor, {words, listener}) do
    fact = %{"fact" => "said", "speaker" => actor, "listener" => listener, "words" => words}
    reply = "You say to #{Facts.name(rows, listener)}: \"#{words}\""

    case offer(rows, {listener, actor}, words) do
      nil -> {:said, [fact], reply}
      offer -> {:said, [fact, offer], reply <> " " <> offered(rows, offer)}
    end
  end

  # The listener's offer when the words ask the price of one of its wares.
  defp offer(rows, {listener, actor}, words) do
    case PriceQuestion.reply(rows, listener, words) do
      {:offer, item} -> PriceQuestion.offer(rows, {listener, actor}, item)
      _no_offer -> nil
    end
  end

  defp offered(rows, offer),
    do:
      "#{Facts.name(rows, offer["seller"])} offers the #{Facts.name(rows, offer["item"])} " <>
        "for #{offer["copper"]} copper."
end
