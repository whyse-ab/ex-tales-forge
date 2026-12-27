defmodule TalesForge.Game.Chronicle.Command.FromAnswers.Assemble do
  @moduledoc """
  Assembles a `TalesForge.Game.Chronicle.Command` from a chosen verb grammar
  and its filled slot values. Pure.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Commands.Grammar.Quantity
  alias TalesForge.Game.Chronicle.Facts

  @doc """
  Builds a `Command` for `character` on `rows` from `grammar`, its filled
  slot `args`, and the original free `text`. Handles `/say` directly and
  reads item counts for other verbs.
  """
  @spec command({[Facts.row()], String.t()}, map(), {map(), String.t()}) :: Command.t()
  def command({rows, character}, %{verb: "/say"} = grammar, {args, text}) do
    {who, typed} = Command.resolve(rows, :who, args[:who])

    %Command{
      verb: :say,
      grammar: grammar,
      actor: character,
      words: String.trim(text),
      who: who,
      typed: if(typed, do: %{who: typed}, else: %{}),
      input: text
    }
  end

  def command(who, grammar, {args, text}) do
    args = counted(grammar, args, text)
    Command.new(who, grammar, {named(grammar, args), text})
  end

  defp named(grammar, args) do
    Map.new(grammar.args, fn arg -> {arg.name, args[Command.slot(arg.type)]} end)
    |> Map.reject(fn {_name, value} -> is_nil(value) end)
  end

  defp counted(grammar, args, text) do
    case {Enum.find(grammar.args, &(Command.slot(&1.type) == :what)), args[:what]} do
      {%{type: type}, value} when is_binary(value) ->
        Map.put(args, :what, count(type, value, text))

      _other ->
        args
    end
  end

  defp count(type, value, text) do
    Quantity.asked(
      type,
      Grammar.read(type, value |> String.downcase() |> String.split()),
      {value, text}
    )
    |> cased_item(value)
  end

  defp cased_item({want, item}, value) when is_binary(item), do: {want, cased(value, item)}
  defp cased_item(other, _value), do: other

  defp cased(value, item) do
    case Regex.run(~r/#{Regex.escape(item)}/iu, value) do
      [match] -> match
      _none -> item
    end
  end
end
