defmodule TalesForge.Game.Chronicle.Command do
  @moduledoc """
  A command of the chronicle (#995): one verb, the actor, the named slots
  `who`, `what`, `where`, `about` and `words`, and `input`, the words as
  typed, for the refusal row.

  The slash parser (`TalesForge.Game.Chronicle.Commands.parse/2`) and the
  free-text read (`TalesForge.Game.Chronicle.Talk.Read`) both build it. Both
  resolve the slot words to the ids of things in the world here: a person,
  an item, a hook. A word that names nothing stays as typed, so the command
  module refuses it with its reason. `where` keeps the place words, because
  `/go` reads the way out, the aliases and the spots of the room from them.
  The checks of where a thing is stay in the command modules.

    * `who`: a person id, or the person words as typed.
    * `what`: `{quantity or :all, item id or item words}`, `{:coins, copper}`,
      or nil.
    * `where`: the place words, or nil.
    * `about`: a hook id, or the hook words as typed.
    * `words`: the free text of `/say`, as typed.

  `line/2` is the one
  rendering of a command to its command line: the turn of `/ask` and `/say`
  plays it, and the eval compares it with the gold line. Pure.
  """

  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Facts

  @enforce_keys [:actor]
  defstruct [
    :verb,
    :actor,
    :who,
    :what,
    :where,
    :about,
    :words,
    :input,
    :grammar,
    :offerable,
    typed: %{}
  ]

  @typedoc "The item slot: a quantity and an item, or coins in copper."
  @type what :: {:all | pos_integer(), String.t()} | {:coins, pos_integer()} | nil

  @type t :: %__MODULE__{
          verb: atom() | nil,
          actor: String.t(),
          who: String.t() | nil,
          what: what(),
          where: String.t() | nil,
          about: String.t() | nil,
          words: String.t() | nil,
          input: String.t() | nil,
          grammar: map() | nil,
          typed: map()
        }

  @slots %{person: :who, item: :what, count_and_item: :what, item_or_coins: :what}

  @doc "The slot of the `Command` that a grammar argument of `type` fills."
  @spec slot(atom()) :: :who | :what | :where | :about | :words
  def slot(type) when is_map_key(@slots, type), do: @slots[type]
  def slot(:place), do: :where
  def slot(:hook), do: :about
  def slot(:words), do: :words

  @doc "The verb atom of a grammar verb: `\"/pick up\"` is `:pick_up`."
  @spec verb(String.t()) :: atom()
  def verb(verb) do
    verb |> String.trim_leading("/") |> String.replace(" ", "_") |> String.to_atom()
  end

  @doc """
  The `Command` of `actor` with the `grammar` of its verb and the grammar
  `args` by argument name, as the grammar parser reads them, with the slots
  resolved on `rows`. A slash `/say` finds its listener in its words
  (`split/2`): the listener is `who`, and `words` are the spoken words only.
  """
  @spec new({[Facts.row()], String.t()}, map(), {map(), String.t() | nil}) :: t()
  def new({rows, actor}, grammar, {args, input}) do
    command = %__MODULE__{
      verb: verb(grammar.verb),
      actor: actor,
      input: input,
      grammar: grammar
    }

    filled =
      Enum.reduce(grammar.args, command, fn arg, acc ->
        case Map.fetch(args, arg.name) do
          {:ok, value} -> put_slot(rows, acc, {arg.type, value})
          :error -> acc
        end
      end)

    spoken(rows, filled)
  end

  defp spoken(rows, %__MODULE__{verb: :say} = command) do
    if slash?(command) do
      {words, who} = split(rows, command.words || "")
      %{command | words: words, who: who}
    else
      command
    end
  end

  defp spoken(_rows, command), do: command

  defp put_slot(rows, command, {type, value}) do
    slot = slot(type)
    {value, typed} = resolve(rows, slot, value)

    command
    |> Map.put(slot, value)
    |> Map.update!(:typed, fn typed_slots ->
      if typed, do: Map.put(typed_slots, slot, typed), else: typed_slots
    end)
  end

  @doc """
  The slot `value` with its words resolved to an id on `rows`, and the words
  as typed when they differ from the id: `{value, typed or nil}`.
  """
  @spec resolve([Facts.row()], atom(), term()) :: {term(), term()}
  def resolve(_rows, _slot, nil), do: {nil, nil}

  def resolve(rows, :who, word) do
    case Facts.resolve(rows, Facts.people(rows), word) do
      nil -> {word, nil}
      ^word -> {word, nil}
      id -> {id, word}
    end
  end

  def resolve(_rows, :what, {:coins, _copper} = coins), do: {coins, nil}

  # A plain `:item` argument is the item words, with no quantity.
  def resolve(rows, :what, word) when is_binary(word) do
    case resolve(rows, :what, {:all, word}) do
      {{:all, id}, nil} -> {id, nil}
      {{:all, id}, {:all, typed}} -> {id, typed}
    end
  end

  def resolve(rows, :what, {want, word}) do
    case Facts.resolve(rows, Facts.items(rows), word) do
      nil -> {{want, word}, nil}
      ^word -> {{want, word}, nil}
      id -> {{want, id}, {want, word}}
    end
  end

  def resolve(rows, :about, word) do
    hooks = Enum.map(TalesForge.Game.Chronicle.Hooks.hooks(rows), & &1.id)

    case TalesForge.Game.Chronicle.Hooks.resolve(rows, hooks, word) do
      nil -> {word, nil}
      %{id: ^word} -> {word, nil}
      %{id: id} -> {id, word}
    end
  end

  def resolve(_rows, _slot, value), do: {value, nil}

  @doc "The words of slot `slot` as typed, for a refusal reason: the slot value when they are the same."
  @spec typed(t(), atom()) :: term()
  def typed(%__MODULE__{typed: typed} = command, slot),
    do: Map.get(typed, slot, Map.fetch!(command, slot))

  @doc """
  The command line of `command` on `rows`. A slash command (`input` starts
  with `/` or `'`) is its input, trimmed and in lower case. A `/say` line
  names its listener and leaves the words out (`/say to brenna holt`), or is
  `/say` when it names nobody. A command from free text is the verb, then
  each slot in the grammar's order with its preposition, with the slot words
  as Jev answered them. A slot with no value stays out.
  """
  @spec line([Facts.row()], t()) :: String.t()
  def line(rows, %__MODULE__{verb: :say} = command) do
    case listener(rows, command) do
      {:ok, who} -> "/say to " <> Facts.word(rows, who)
      {:refused, _reason} -> "/say"
    end
  end

  def line(_rows, %__MODULE__{grammar: nil, verb: verb}), do: verb_text(verb)

  def line(rows, %__MODULE__{grammar: grammar} = command) do
    Enum.reduce(grammar.args, grammar.verb, &(&2 <> phrase(&1, shown(rows, command, &1))))
  end

  defp shown(rows, command, %{type: :person}), do: command.who && word(rows, command, :who)

  defp shown(_rows, command, %{type: :hook}), do: command.about && typed(command, :about)

  defp shown(_rows, command, %{type: :place}) when is_binary(command.where) do
    if slash?(command), do: String.downcase(command.where), else: command.where
  end

  defp shown(_rows, _command, %{type: :place}), do: nil
  defp shown(_rows, command, %{type: :words}), do: command.words

  defp shown(_rows, command, _item) do
    case command.what do
      nil ->
        nil

      {:coins, copper} ->
        coins(copper)

      {want, item} ->
        item =
          if slash?(command) do
            String.downcase(item)
          else
            {_want, typed} = typed(command, :what)
            typed
          end

        if want == :all, do: item, else: "#{want} #{item}"
    end
  end

  # The person words as answered, or the lowercase name of the person.
  defp word(rows, command, :who) do
    case typed(command, :who) do
      who when who == command.who -> Facts.word(rows, who)
      typed -> typed
    end
  end

  @units [{"gold", 500}, {"silver", 10}, {"copper", 1}]

  defp coins(copper) do
    {unit, size} = Enum.find(@units, fn {_unit, size} -> rem(copper, size) == 0 end)
    n = div(copper, size)
    "#{n} #{unit}#{if n > 1, do: "s", else: ""}"
  end

  defp slash?(%__MODULE__{input: <<lead, _::binary>>}) when lead in [?/, ?'], do: true
  defp slash?(_command), do: false

  defp verb_text(:offer_lead), do: "offer_lead"
  defp verb_text(verb), do: "/" <> (verb |> Atom.to_string() |> String.replace("_", " "))

  @doc """
  The listener of the `/say` `command`: `{:ok, person}`, or a refusal. The
  listener is `who`; with no `who`, it is the one other person here.
  """
  @spec listener([Facts.row()], t()) :: {:ok, String.t()} | {:refused, String.t()}
  def listener(rows, %__MODULE__{actor: actor, who: who} = command) do
    here = Facts.perceived(rows, actor).people

    cond do
      who == nil -> alone(rows, here)
      who in here -> {:ok, who}
      who in Facts.people(rows) -> {:refused, "you see no #{Facts.word(rows, who)} here"}
      true -> {:refused, "you see no #{typed(command, :who)} here"}
    end
  end

  defp alone(_rows, [one]), do: {:ok, one}
  defp alone(_rows, []), do: {:refused, "nobody here hears you"}

  defp alone(rows, many),
    do: {:refused, "say who you speak to: #{Enum.map_join(many, " or ", &Facts.name(rows, &1))}"}

  @doc """
  The spoken words and the listener of the `/say` text `text` of a slash
  command: the text splits at the last "to" when the text after it names a
  person of the chronicle. Else all the text is words, and the listener is
  nil.
  """
  @spec split([Facts.row()], String.t()) :: {String.t(), String.t() | nil}
  def split(rows, text), do: addressed(rows, text) || {text, nil}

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

  defp phrase(_arg, nil), do: ""
  defp phrase(%{prep: nil}, value), do: " " <> value
  defp phrase(%{prep: prep}, value), do: " #{prep} #{value}"

  @doc """
  The `Command` that Elixir builds from the slot `answers` of Jev
  (`%{verb: "/give", person: "brenna", item: "axe"}`) for the free `text` of
  `actor` on `rows`, with Jev's `menu`: `{:ok, command}`, `{:clarify, reason}`
  when a required argument has no answer, or nil when the verb is none or
  not offered.
  """
  @spec from_answers({[Facts.row()], String.t(), map()}, String.t(), map()) ::
          {:ok, t()} | {:clarify, map()} | nil
  def from_answers({rows, actor, menu}, text, answers) do
    with grammar when is_map(grammar) <- Enum.find(menu.verbs, &(&1.verb == answers[:verb])) do
      built({rows, actor, text}, grammar, filled(grammar, {menu, answers, text}))
    end
  end

  defp built({rows, actor, text}, grammar, filled) do
    case missing(grammar, filled) do
      nil ->
        args = Map.new(filled, fn {arg, value} -> {slot(arg.type), value} end)
        {:ok, said({rows, actor}, grammar, {args, text})}

      arg ->
        {:clarify,
         %{
           verb: String.trim_leading(grammar.verb, "/"),
           argument: arg.name,
           problem: :missing,
           given: String.split(text)
         }}
    end
  end

  # The answered values of the arguments that `grammar` uses.
  defp filled(grammar, answers) do
    for arg <- grammar.args,
        value = value(arg, answers),
        value != nil,
        do: {arg, value}
  end

  # The first required argument with no value, or nil.
  defp missing(grammar, filled) do
    Enum.find(grammar.args, fn arg ->
      not arg.optional and not List.keymember?(filled, arg, 0)
    end)
  end

  defp said({rows, actor}, %{verb: "/say"} = grammar, {args, text}) do
    %__MODULE__{
      verb: :say,
      grammar: grammar,
      actor: actor,
      words: String.trim(text),
      who: resolved(rows, :who, args[:who]),
      input: text
    }
    |> put_typed(rows, args[:who])
  end

  defp said(who, grammar, {args, text}) do
    args = counted(grammar, args)
    new(who, grammar, {named(grammar, args), text})
  end

  # `Command.new/3` reads args by the grammar's argument names.
  defp named(grammar, args) do
    Map.new(grammar.args, fn arg -> {arg.name, args[slot(arg.type)]} end)
    |> Map.reject(fn {_name, value} -> is_nil(value) end)
  end

  # An item answer is item words with an optional number, as the parser reads
  # it. The words keep their case, as Jev answered them.
  defp counted(grammar, args) do
    case {Enum.find(grammar.args, &(slot(&1.type) == :what)), args[:what]} do
      {%{type: type}, value} when is_binary(value) ->
        Map.put(args, :what, count(type, value))

      _other ->
        args
    end
  end

  defp count(type, value) do
    case Grammar.parse(
           Grammar.new("/x", "", [Grammar.arg(:item, type)]),
           ["/x" | String.split(value)]
         ) do
      {:ok, %{item: {:coins, _copper} = coins}} -> coins
      {:ok, %{item: {want, item}}} -> {want, cased(value, item)}
      _unclear -> {:all, value}
    end
  end

  # `item` in the case of `value`.
  defp cased(value, item) do
    case Regex.run(~r/#{Regex.escape(item)}/iu, value) do
      [match] -> match
      _none -> item
    end
  end

  defp resolved(_rows, _slot, nil), do: nil
  defp resolved(rows, slot, word), do: rows |> resolve(slot, word) |> elem(0)

  defp put_typed(command, _rows, nil), do: command

  defp put_typed(command, rows, word) do
    case resolve(rows, :who, word) do
      {_id, nil} -> command
      {_id, typed} -> %{command | typed: %{who: typed}}
    end
  end

  defp value(%{type: :words}, {_menu, _answers, text}), do: String.trim(text)

  defp value(arg, {menu, answers, _text}) do
    case Grammar.slot(arg.type) do
      nil -> nil
      :person -> answers[:person] || menu.person
      slot -> answers[slot]
    end
  end

  @doc """
  The command line for the eval of the slash `input` of `actor` on `rows`,
  from the reply of the slash parser. A `/say` that the engine refuses is
  `"none"`. A clarify or an unknown verb is the input, trimmed and in lower
  case.
  """
  @spec slash_line([Facts.row()], term(), String.t()) :: String.t()
  def slash_line(rows, {:ok, %__MODULE__{verb: :say} = command}, _input) do
    case listener(rows, command) do
      {:ok, _who} -> line(rows, command)
      {:refused, _reason} -> "none"
    end
  end

  def slash_line(rows, {:ok, %__MODULE__{} = command}, _input), do: line(rows, command)

  def slash_line(_rows, _clarify_or_error, input),
    do: input |> String.trim() |> String.downcase()

  @doc "The command line of a read result of from_answers or pick, or none."
  @spec read_line([Facts.row()], term()) :: String.t()
  def read_line(rows, {:ok, %__MODULE__{} = command}), do: line(rows, command)
  def read_line(_rows, _clarify_or_none), do: "none"

  @doc """
  The command line the turn of `/ask` or `/say` plays. A `/say` line keeps
  the words said, as before: the typed line for a slash command, and the
  player's own `text` for free text.
  """
  @spec turn_line([Facts.row()], t(), String.t()) :: String.t()
  def turn_line(_rows, %__MODULE__{verb: :say, input: <<lead, _::binary>>} = c, _text)
      when lead in [?/, ?'],
      do: c.input

  def turn_line(rows, %__MODULE__{verb: :say} = c, text) do
    case line(rows, c) do
      "/say to " <> who -> "/say #{String.trim(text)} to #{who}"
      "/say" -> "/say #{String.trim(text)}"
    end
  end

  def turn_line(rows, command, _text), do: line(rows, command)
end
