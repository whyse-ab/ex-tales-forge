defmodule TalesForge.Game.Chronicle.Commands.Grammar do
  @moduledoc """
  The grammar of one slash command, and the one parser that reads it.
  Each command module of `TalesForge.Game.Chronicle.Commands` declares its
  grammar. The parser, Jev's slot questions
  (`TalesForge.Game.Chronicle.Talk.Read`) and the slash chips
  (`TalesForge.Game.Chronicle.Layers.Stack`) all read that one declaration.

  A command is a verb, then arguments in order. An argument can start with a
  fixed preposition: `/sell 2 rations to brenna`, `/ask brenna about osric`.
  The language has prepositions and no flags (decision 0035).

  An argument has a type:

    * `:item`: item words.
    * `:count_and_item`: item words with an optional number before them.
    * `:item_or_coins`: as `:count_and_item`, or an amount of coin
      (`2 silver`).
    * `:person`: person words.
    * `:hook`: hook words.
    * `:place`: place words. A leading "to" is dropped (`/go to the tavern`).
    * `:words`: free text (`/say Good evening, mam to brenna`). It takes all
      the words that follow, with the case and the punctuation as typed. The
      command finds the person in them (`/say`).

  The parser reads the verb, the prepositions and the other types in lower
  case.

  Each argument type except `:words` is filled by one slot question to Jev
  (`slot/1`): the three item types share the item question.

  A command can have a condition for Jev's verb question (`:needs`):
  `:open_offer` (an offer to the actor is open), `:layers` (the merged
  layers of allowed commands name the argument values) or `:object` (a smart
  object here offers the verb to the actor, `TalesForge.Game.Chronicle.Objects`).
  """

  @typedoc "The type of an argument."
  @type type :: :item | :count_and_item | :item_or_coins | :person | :hook | :place | :words

  @typedoc "The slot question of Jev that fills an argument (#977)."
  @type slot :: :person | :item | :hook | :place

  @typedoc "One argument: its name, type, preposition (or nil) and if it is optional."
  @type arg :: %{name: atom(), type: type(), prep: String.t() | nil, optional: boolean()}

  @typedoc "The declaration of a command."
  @type t :: %{
          verb: String.t(),
          aliases: [String.t()],
          args: [arg()],
          help: String.t(),
          needs: nil | :open_offer | :layers | :object
        }

  @typedoc "Why a known verb needs more words."
  @type reason :: %{
          required(:verb) => String.t(),
          required(:argument) => atom(),
          required(:problem) => :missing | :unclear,
          required(:given) => [String.t()],
          optional(:options) => [String.t()]
        }

  @doc "The grammar of the command module."
  @callback grammar() :: t()

  @doc "Reads the `words` of an input as typed: its args, a clarify reason, or `:error` for another verb."
  @callback parse([String.t()]) :: {:ok, map()} | {:clarify, reason()} | :error

  @doc "Checks the command against the chronicle rows: the facts and the reply, or a refusal."
  @callback run([map()], String.t(), map()) ::
              {:ok, [map()], String.t()} | {:refused, String.t()} | {:ask, map()}

  @doc "One argument of a grammar."
  @spec arg(atom(), type(), keyword()) :: arg()
  def arg(name, type, opts \\ []),
    do: %{name: name, type: type, prep: opts[:prep], optional: opts[:optional] == true}

  @doc "The slot question that fills an argument of type `type`, or nil for free text."
  @spec slot(type()) :: slot() | nil
  def slot(:words), do: nil
  def slot(type) when type in [:item, :count_and_item, :item_or_coins], do: :item
  def slot(type), do: type

  @doc "A grammar with no aliases and no condition (set `:aliases` and `:needs` on the map)."
  @spec new(String.t(), String.t(), [arg()]) :: t()
  def new(verb, help, args),
    do: %{verb: verb, aliases: [], args: args, help: help, needs: nil}

  @doc """
  Reads `words` with `grammar`: `{:ok, args}` with a map of the arguments by
  name, `{:clarify, reason}` when the verb is known and an argument is
  missing or unclear, or `:error` when the words are not this verb.
  """
  @spec parse(t(), [String.t()]) :: {:ok, map()} | {:clarify, reason()} | :error
  def parse(grammar, typed) do
    case after_verb(grammar, Enum.map(typed, &String.downcase/1)) do
      nil -> :error
      [] when grammar.args == [] -> {:ok, %{}}
      _rest when grammar.args == [] -> :error
      rest -> fill(grammar, rest, typed)
    end
  end

  # The words after the verb or one of its aliases, or nil.
  defp after_verb(grammar, words) do
    Enum.find_value([grammar.verb | grammar.aliases], fn verb ->
      verb_words = String.split(verb)

      if Enum.take(words, length(verb_words)) == verb_words,
        do: Enum.drop(words, length(verb_words))
    end)
  end

  # Each argument takes the words up to the preposition of the next one.
  # `typed` is the input as typed.
  defp fill(grammar, rest, typed) do
    nexts = tl(grammar.args) ++ [nil]

    result =
      grammar.args
      |> Enum.zip(nexts)
      |> Enum.reduce_while({rest, %{}}, &step({grammar, rest, typed}, &1, &2))

    case result do
      {:clarify, _reason} = clarify -> clarify
      {_left, args} -> {:ok, args}
    end
  end

  defp step({grammar, given, typed}, {arg, next}, {words, args}) do
    {mine, left} = take(arg, skip_prep(words, arg.prep), {next && next.prep, typed})

    case value(arg, mine) do
      :skip -> {:cont, {left, args}}
      {:ok, value} -> {:cont, {left, Map.put(args, arg.name, value)}}
      problem -> {:halt, {:clarify, reason(grammar, arg, {problem, given})}}
    end
  end

  defp skip_prep(words, nil), do: words
  defp skip_prep([prep | words], prep), do: words
  defp skip_prep(_words, _prep), do: []

  # A free text argument takes all the words that follow, as typed.
  defp take(%{type: :words}, words, {_prep, typed}), do: {Enum.take(typed, -length(words)), []}
  defp take(_arg, words, {nil, _given}), do: {words, []}
  defp take(_arg, words, {prep, _given}), do: Enum.split_while(words, &(&1 != prep))

  defp reason(grammar, arg, {problem, given}) do
    %{
      verb: String.trim_leading(grammar.verb, "/"),
      argument: arg.name,
      problem: problem,
      given: given
    }
  end

  defp value(%{optional: true}, []), do: :skip
  defp value(%{type: type}, words), do: read(type, words)

  @doc """
  Reads one argument of type `type` from `words`, in lower case:
  `{:ok, value}`, `:missing` when there are no words, or `:unclear`. The
  slash parser and the free-text read (`TalesForge.Game.Chronicle.Command`)
  use it, so one place reads a quantity and an item (`2 rations`).
  """
  @spec read(type(), [String.t()]) :: {:ok, term()} | :missing | :unclear
  def read(_type, []), do: :missing

  def read(type, words) when type in [:person, :hook, :item, :words],
    do: {:ok, join(words)}

  def read(:place, ["to"]), do: :missing
  def read(:place, ["to" | words]), do: {:ok, join(words)}
  def read(:place, words), do: {:ok, join(words)}
  def read(type, words), do: counted(type, words)

  defp join(words), do: Enum.join(words, " ")

  # A number alone names no item.
  defp counted(type, [word] = words) do
    case Integer.parse(word) do
      {_n, ""} -> :unclear
      _word -> {:ok, coins(type, count(words))}
    end
  end

  defp counted(type, words), do: {:ok, coins(type, count(words))}

  # `{quantity or :all, item words}`: a leading number is the quantity.
  defp count([n | [_ | _] = rest] = words) do
    case Integer.parse(n) do
      {q, ""} when q > 0 -> {q, join(rest)}
      _not_a_number -> {:all, join(words)}
    end
  end

  defp count(words), do: {:all, join(words)}

  @units %{"copper" => 1, "silver" => 10, "gold" => 500}

  # An amount is a number and coin words only.
  defp coins(:item_or_coins, {n, units} = item) when is_integer(n) do
    words = String.split(units)

    if Enum.all?(words, &Map.has_key?(@units, String.trim_trailing(&1, "s"))) do
      unit = words |> hd() |> String.trim_trailing("s")
      {:coins, n * @units[unit]}
    else
      item
    end
  end

  defp coins(_type, item), do: item
end
