defmodule TalesForge.Game.Chronicle.Talk.Read do
  @moduledoc """
  The Elixir part of the free-text read (#977). Known structured input is an
  Elixir function (the call-type rule), so Jev only picks the catalogue line.

    * `answer/3`: while an offer to the actor is open, a short yes ("ok",
      "yes", "yeah", "yep", "aye", "sure") is `/accept`, and a short no
      ("no", "nah", "nope", "no thanks") is `/decline`. With no open offer,
      these words go to Jev as speech.
    * `options/1`: the option text that Jev sees for each catalogue line. A
      `/say` line becomes "say these words to someone here", so it looks like
      speech. `line/2` maps the picked option back to its catalogue line.
    * `command/3`: the slash command for the catalogue line that Jev picked.
      The code fills the player's own words for `/say`, and the person for a line that leaves the
      person out (`/ask`, `/buy`, `/give`, `/sell`, `/say`).

  The person is the person here that the text names. With no person named,
  it is the seller of the open offer (`/buy`), or the one other person here.
  With no person found, the line goes to the engine as it is, and the engine
  asks or refuses. Pure.
  """

  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers

  @yes ~w(ok yes yeah yep aye sure)
  @no ["no", "nah", "nope", "no thanks"]

  @typedoc "The options that Jev sees, and the catalogue line of each option."
  @type options :: %{String.t() => String.t()}

  @doc """
  `/accept` or `/decline` when `text` is a short yes or no and an offer to
  `actor` is open, else nil.
  """
  @spec answer([Facts.row()], String.t(), String.t()) :: String.t() | nil
  def answer(rows, actor, text) do
    words =
      text
      |> String.downcase()
      |> String.replace(~r/[^\p{L}\s]/u, "")
      |> String.split()
      |> Enum.join(" ")

    if Offers.open(rows, actor) != nil do
      cond do
        words in @yes -> "/accept"
        words in @no -> "/decline"
        true -> nil
      end
    end
  end

  @doc """
  The option text of each catalogue line in `commands`, in the same order,
  mapped to its line: `{option texts, option => line}`. The `/say` line
  becomes "say these words to someone here".
  """
  @spec options([String.t()]) :: {[String.t()], options()}
  def options(commands) do
    pairs = Enum.map(commands, &{option(&1), &1})
    {Enum.map(pairs, &elem(&1, 0)), Map.new(pairs)}
  end

  defp option("/say"), do: "say these words to someone here"
  defp option(line), do: line

  @doc "The catalogue line of the option `option` that Jev picked."
  @spec line(options(), String.t()) :: String.t()
  def line(options, option), do: Map.get(options, option, option)

  @doc """
  The slash command that the free text `text` of the actor asks for, or nil
  for none. A short yes or no to an open offer is `answer/3`. Else `jev`
  reads the text and picks a catalogue line, and the code fills the words
  and the person (`command/3`).
  """
  @spec pick(
          {[Facts.row()], String.t()},
          String.t(),
          (String.t() -> {:ok, String.t()} | :none)
        ) :: String.t() | nil
  def pick({rows, actor} = who, text, jev) do
    answer(rows, actor, text) ||
      case jev.(text) do
        {:ok, line} -> command(who, line, text)
        :none -> nil
      end
  end

  @doc "The slash command for the catalogue `line` that Jev picked for `text` of `actor`."
  @spec command({[Facts.row()], String.t()}, String.t(), String.t()) :: String.t()
  def command({rows, actor}, "/say", text) do
    words = "/say " <> said(text)

    case listener(rows, actor, text) do
      nil -> words
      person -> words <> " to " <> Facts.word(rows, person)
    end
  end

  def command({rows, _actor} = who, line, text) do
    case person_arg(line) do
      nil ->
        line

      {grammar, arg} ->
        case person(who, line, text) do
          nil -> line
          person -> put_person(line, {grammar, arg}, Facts.word(rows, person))
        end
    end
  end

  @doc """
  The Jev request of the eval, with each option mapped back to its catalogue
  line. `:none` stays `:none`.
  """
  @spec relabel({:ok, map()} | :none, [String.t()]) :: {:ok, map()} | :none
  def relabel(:none, _commands), do: :none

  def relabel({:ok, request}, commands) do
    {_texts, options} = options(commands)
    {:ok, %{request | labels: Map.new(request.labels, fn {k, o} -> {k, line(options, o)} end)}}
  end

  @doc """
  The listener of the free-text line `text` of `actor`: the person here that
  the line addresses, else the one other person here, else nil.
  """
  @spec listener([Facts.row()], String.t(), String.t()) :: String.t() | nil
  def listener(rows, actor, text) do
    addressed(rows, actor, text) || only_other(rows, actor)
  end

  # The player's words as `/say` takes them: a leading "`" (a MUD tell) and
  # quotes around the line are not words.
  defp said(text) do
    text = text |> String.trim() |> String.trim_leading("`") |> String.trim()

    case Regex.run(~r/^"(.*)"$/su, text) do
      [_, inner] -> String.trim(inner)
      nil -> text
    end
  end

  # The person here that the line addresses: a name at the start
  # ("Brenna, any bread?", "Rusk: ..."), at the end ("hello Rusk"), or after
  # "to" at the end ("evening to rusk").
  defp addressed(rows, actor, text) do
    here = Facts.perceived(rows, actor).people
    words = text |> said() |> String.downcase() |> String.split(~r/[^\p{L}\p{N}'-]+/u, trim: true)

    Enum.find(here, &starts_with_name?(rows, &1, words)) ||
      Enum.find(here, &ends_with_name?(rows, &1, drop_to(words)))
  end

  defp drop_to(words) do
    case Enum.split(words, -2) do
      {front, ["to", _name]} -> front ++ [List.last(words)]
      _other -> words
    end
  end

  defp starts_with_name?(_rows, _person, []), do: false

  defp starts_with_name?(rows, person, [first | _rest]),
    do: first in names(rows, person)

  defp ends_with_name?(_rows, _person, []), do: false

  defp ends_with_name?(rows, person, words) do
    # A name at the end is an address only when words come before it.
    length(words) > 1 and List.last(words) in names(rows, person)
  end

  # The id, the name and the first name of a person, in lower case.
  defp names(rows, person) do
    name = Facts.word(rows, person)
    [person, name, hd(String.split(name))]
  end

  defp only_other(rows, actor) do
    case Facts.perceived(rows, actor).people do
      [one] -> one
      _none_or_many -> nil
    end
  end

  # The grammar and the person argument of the command of `line`, when the
  # line leaves the person out.
  defp person_arg(line) do
    Enum.find_value(Commands.all(), fn command ->
      grammar = command.grammar()

      with true <- line == grammar.verb or String.starts_with?(line, grammar.verb <> " "),
           %{} = arg <- Enum.find(grammar.args, &(&1.type == :person)) do
        {grammar, arg}
      end
    end)
  end

  # The person of a trade or ask line: the person here that the text names,
  # else the seller of the open offer for a buy, else the one other person.
  defp person({rows, actor} = who, line, text) do
    here = Facts.perceived(rows, actor).people
    words = text |> String.downcase() |> String.split(~r/[^\p{L}\p{N}'-]+/u, trim: true)

    case Enum.filter(here, fn person -> Enum.any?(names(rows, person), &(&1 in words)) end) do
      [one] -> one
      _none_or_many -> fallback(who, line, here)
    end
  end

  # With no person named, or more than one: the seller of the open offer
  # for a buy, else the one other person here.
  defp fallback({rows, actor} = who, line, _here),
    do: offer_seller(who, line) || only_other(rows, actor)

  defp offer_seller({rows, actor}, "/buy" <> _item) do
    here = Facts.perceived(rows, actor).people

    case Offers.open(rows, actor) do
      %{seller: seller} -> if seller in here, do: seller
      nil -> nil
    end
  end

  defp offer_seller(_who, _line), do: nil

  # Puts `person` where the grammar has its person argument.
  defp put_person(line, {grammar, arg}, person) do
    phrase = if arg.prep, do: " #{arg.prep} #{person}", else: " #{person}"

    if hd(grammar.args).name == arg.name do
      verb = grammar.verb
      rest = String.replace_prefix(line, verb, "")
      verb <> phrase <> rest
    else
      line <> phrase
    end
  end
end
