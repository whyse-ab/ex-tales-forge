defmodule TalesForge.Game.Chronicle.Talk.Read do
  @moduledoc """
  The free-text read of players and NPCs (#977, decision 0050). Pure.

    * `answer/3`: while an offer to the actor is open, a short yes ("ok",
      "yes", "yeah", "yep", "aye", "sure") is `/accept`, and a short no
      ("no", "nah", "nope", "no thanks") is `/decline`, with no Jev call.
      Known structured input is an Elixir function (the call-type rule).
      With no open offer, these words are speech.
    * `questions/1`: the slot questions of one Jev call. "What verb?" has one
      option for each offered verb, with example phrasings. "Who does the
      speaker talk to?", "What item?", and the hook and place questions are asked only
      when an offered verb uses that slot type. The options add up instead
      of multiplying.
    * `command/3`: Elixir builds the `Command`
      (`TalesForge.Game.Chronicle.Command`) from the grammar of the verb and
      the slot answers. The slots hold the ids of things in the world. A
      slot answer that the verb does not use is ignored. A person argument
      with no answer takes the fallback person of the menu (the seller of
      the open offer, or the one other person here). `/say` takes its words
      from the player's text, and `who` from the person answer.
    * `pick/3`: the `Command` that Elixir or Jev reads from free text:
      `{:ok, command}`, `{:clarify, reason}`, or nil for speech.
  """

  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers

  @replies Map.merge(
             Map.new(~w(ok yes yeah yep aye sure), &{&1, "/accept"}),
             Map.new(["no", "nah", "nope", "no thanks"], &{&1, "/decline"})
           )

  @verb "The player typed this text in a text adventure. Which game command does the text ask for? " <>
          "Talking to someone is /say: a greeting, a question, a remark or observation, or a reply such as hmm or ok. " <>
          "A wish said to a named person is /say too."
  @no_verb "None: a gesture (such as :nods or waves) or an action that has no command " <>
             "(such as sits by the fire)."

  @examples %{
    "/look" => ~s("look around", "what is on the ground?"),
    "/leads" => ~s("what leads do I have?", "my leads"),
    "/skills" => ~s("what skills do I have?", "my skills"),
    "/pick up" => ~s("pick up the axe", "take the pouch", "grab the pins"),
    "/pick" => ~s("pick the lock", "try my lockpicks on the crate"),
    "/search" =>
      ~s("I search the place", "I check behind the counter", "I look for anything hidden"),
    "/drop" => ~s("drop the rope", "put my axe down"),
    "/offer" => ~s("a bowl of stew is 5 copper", "I can sell you ale"),
    "/give" => ~s("give 2 rations to Brenna", "hand her a coin"),
    "/buy" => ~s("buy ale", "I'll take a stew", "I buy a stew from Brenna"),
    "/sell" => ~s("sell my axe to Brenna", "want these arrows?"),
    "/accept" => ~s("deal", "agreed, here is the coin"),
    "/decline" => ~s("no deal", "too much for me"),
    "/ask" => ~s("ask Brenna about the nest", "what do you know about the mine?"),
    "offer_lead" => ~s("old Osric needs help with the nest up the hill"),
    "/say" =>
      ~s(talking, such as "Hello", "Cobb, I'd like a drink", "'Good evening", "The night was cold.", a price like "20 silver", banter like "I'll pour my own drink, thanks!", or introducing someone like "I bring forward Tomas to Brenna"),
    "/go" => ~s("go to the market square", "walk to the inn", "I'm leaving", "leave the tavern")
  }

  @slots [
    person:
      {"Who does the speaker talk to? The person that the text names or addresses, " <>
         "not the person who sells what the text names. For example " <>
         ~s("Rusk, a word?" is Rusk, "how much, Brenna?" is Brenna and "cobb come here" is Cobb.),
       "Nobody: the text names no person."},
    item:
      {"Which item does the text name? For example " <>
         ~s("buy ale" is ale and "give her a coin" is 1 copper.),
       "Nothing: the text names no item."},
    hook:
      {"Which lead or topic does the text name? For example " <>
         ~s("ask about the nest" is the nest lead.), "No lead: the text names no lead."},
    place:
      {"Which place does the text go to or name? For example " <>
         ~s("go to the market square" is the market square, and "I'm leaving" or "leave the tavern" is out.),
       "No place: the text stays here and names no place."}
  ]

  @doc """
  `/accept` or `/decline` when `text` is a short yes or no and an offer to
  `actor` is open, else nil.
  """
  @spec answer([Facts.row()], String.t(), String.t()) :: Command.t() | nil
  def answer(rows, actor, text) do
    words =
      text
      |> String.downcase()
      |> String.replace(~r/[^\p{L}\s]/u, "")
      |> String.split()
      |> Enum.join(" ")

    if Offers.open(rows, actor) && @replies[words],
      do: %Command{verb: Command.verb(@replies[words]), actor: actor, input: text}
  end

  @doc """
  The `Command` that the free text `text` of `actor` asks for on `rows`
  (`{rows, actor}`), `{:clarify, reason}` for a verb with a missing
  argument, or nil for none (speech). A short yes or no to an open offer is
  `answer/3`. Else `reader` (the Jev call of the adapter) answers the slot
  questions against the menu (`Allowed.commands/3`), and `command/3` builds
  the `Command`.
  """
  @spec pick({[Facts.row()], String.t()}, String.t(), (Allowed.menu() ->
                                                         {:ok, map()} | :none)) ::
          {:ok, Command.t()} | {:clarify, map()} | nil
  def pick({rows, actor}, <<lead, _::binary>> = input, _reader) when lead in [?/, ?'] do
    with :error <- Commands.parse({rows, actor}, input),
         do: {:ok, %Command{actor: actor, input: input}}
  end

  def pick({rows, actor} = who, text, reader) do
    known(
      __MODULE__.Leave.read(rows, actor, text) || answer(rows, actor, text),
      {who, text, reader}
    )
  end

  defp known(nil, {{rows, actor} = who, text, reader}) do
    case reader.(Allowed.commands(rows, actor)) do
      {:ok, answers} -> command(who, text, answers)
      :none -> nil
    end
  end

  defp known(%Command{} = command, _call), do: {:ok, command}
  defp known(read, _call), do: read

  @doc """
  The `Command` that Elixir builds from the slot `answers` of Jev
  (`%{verb: "/give", person: "brenna", item: "axe"}`) for the free `text` of
  `actor` on `rows` (`{rows, actor}`): `{:ok, command}`, `{:clarify, reason}`
  when a required argument has no answer, or nil when the verb is none or
  not offered. The grammar of the verb tells which slots it uses. A slot
  answer that the verb does not use is ignored. A person argument with no
  answer takes the fallback person of the menu (the seller of the open
  offer, or the one other person here). `/say` takes `words` from `text`.
  """
  @spec command({[Facts.row()], String.t()}, String.t(), map()) ::
          {:ok, Command.t()} | {:clarify, map()} | nil
  def command({rows, actor}, text, answers),
    do: command({rows, actor, Allowed.commands(rows, actor)}, text, answers)

  @spec command({[Facts.row()], String.t(), Allowed.menu()}, String.t(), map()) ::
          {:ok, Command.t()} | {:clarify, map()} | nil
  def command(who, text, answers), do: Command.FromAnswers.build(who, text, answers)

  @doc """
  The questions of one Jev call for `menu` (`TalesForge.AI.Jev.pick/3`): the
  verb question, then one question for each slot type that has options.
  """
  @spec questions(Allowed.menu()) :: keyword(map())
  def questions(menu) do
    verb = %{
      question: @verb,
      options: Enum.map(menu.verbs, &{&1.verb, label(&1)}),
      none: @no_verb
    }

    slots =
      for {slot, {question, none}} <- @slots,
          options = Map.get(menu.slots, slot, []),
          options != [],
          do:
            {slot,
             %{question: question, options: Enum.map(options, &slot_option(slot, &1)), none: none}}

    [{:verb, verb} | slots]
  end

  defp slot_option(:place, "out"), do: {"out", "out (leaving or walking out)"}
  defp slot_option(_slot, value), do: {value, value}

  defp label(grammar) do
    examples = @examples[grammar.verb]

    if examples,
      do: "#{grammar.verb}: #{grammar.help} For example #{examples}.",
      else: "#{grammar.verb}: #{grammar.help}"
  end
end
