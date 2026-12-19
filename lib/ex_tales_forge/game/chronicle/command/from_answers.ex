defmodule TalesForge.Game.Chronicle.Command.FromAnswers do
  @moduledoc """
  Builds a `TalesForge.Game.Chronicle.Command` from Jev's slot answers for
  free text (#995, #1061). Pure.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Rules.Movement

  @doc """
  The `Command` that Elixir builds from the slot `answers` of Jev
  (`%{verb: "/give", person: "brenna", item: "axe"}`) for the free `text` of
  `actor` on `rows`, with Jev's `menu`: `{:ok, command}`, `{:clarify, reason}`
  when a required argument has no answer, or nil when the verb is none or
  not offered.
  """
  @spec build({[Facts.row()], String.t(), map()}, String.t(), map()) ::
          {:ok, Command.t()} | {:clarify, map()} | nil
  def build({rows, actor, menu}, text, answers) do
    with grammar when is_map(grammar) <- Enum.find(menu.verbs, &(&1.verb == answers[:verb])) do
      built({rows, actor, text}, grammar, filled(grammar, {menu, answers, text}))
    end
  end

  defp built({rows, actor, text}, grammar, filled) do
    case missing(grammar, filled) do
      nil -> ok_command({rows, actor, text}, grammar, filled)
      %{type: :place} = arg -> fill_way_out({rows, actor, text}, grammar, {filled, arg})
      arg -> missing_clarify(grammar, arg, text)
    end
  end

  defp ok_command({rows, actor, text}, grammar, filled) do
    args = Map.new(filled, fn {arg, value} -> {Command.slot(arg.type), value} end)
    {:ok, said({rows, actor}, grammar, {args, text})}
  end

  defp fill_way_out({rows, actor, text}, grammar, {filled, arg}) do
    case way_out_place(rows, actor, text) do
      place when is_binary(place) ->
        ok_command({rows, actor, text}, grammar, [{arg, place} | filled])

      nil ->
        missing_clarify(grammar, arg, text)
    end
  end

  defp way_out_place(rows, actor, text) do
    if Intent.way_out_text?(text) do
      Movement.way_out(Facts.world(rows), Facts.place(rows, actor))
    end
  end

  defp missing_clarify(grammar, arg, text) do
    {:clarify,
     %{
       verb: String.trim_leading(grammar.verb, "/"),
       argument: arg.name,
       problem: :missing,
       given: String.split(text)
     }}
  end

  defp filled(grammar, answers) do
    for arg <- grammar.args,
        value = value(arg, answers),
        value != nil,
        do: {arg, value}
  end

  defp missing(grammar, filled) do
    Enum.find(grammar.args, fn arg ->
      not arg.optional and not List.keymember?(filled, arg, 0)
    end)
  end

  defp said({rows, actor}, %{verb: "/say"} = grammar, {args, text}) do
    %Command{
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
    Command.new(who, grammar, {named(grammar, args), text})
  end

  defp named(grammar, args) do
    Map.new(grammar.args, fn arg -> {arg.name, args[Command.slot(arg.type)]} end)
    |> Map.reject(fn {_name, value} -> is_nil(value) end)
  end

  defp counted(grammar, args) do
    case {Enum.find(grammar.args, &(Command.slot(&1.type) == :what)), args[:what]} do
      {%{type: type}, value} when is_binary(value) ->
        Map.put(args, :what, count(type, value))

      _other ->
        args
    end
  end

  defp count(type, value) do
    case Grammar.read(type, value |> String.downcase() |> String.split()) do
      {:ok, {:coins, _copper} = coins} -> coins
      {:ok, {want, item}} -> {want, cased(value, item)}
      _unclear -> {:all, value}
    end
  end

  defp cased(value, item) do
    case Regex.run(~r/#{Regex.escape(item)}/iu, value) do
      [match] -> match
      _none -> item
    end
  end

  defp resolved(_rows, _slot, nil), do: nil
  defp resolved(rows, slot, word), do: rows |> Command.resolve(slot, word) |> elem(0)

  defp put_typed(command, _rows, nil), do: command

  defp put_typed(command, rows, word) do
    case Command.resolve(rows, :who, word) do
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
end
