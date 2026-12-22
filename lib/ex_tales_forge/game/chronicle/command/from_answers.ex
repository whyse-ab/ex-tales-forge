defmodule TalesForge.Game.Chronicle.Command.FromAnswers do
  @moduledoc """
  Builds a `TalesForge.Game.Chronicle.Command` from Jev's slot answers for
  free text (#995, #1061). Pure.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Commands.Seller
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.ItemWords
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
      grammar = speech_unless_lead(grammar, {menu, answers, text})

      filled =
        ItemWords.adjust_pick_up(
          {rows, actor, text},
          grammar,
          filled(grammar, {menu, answers, text})
        )

      built({rows, actor, text}, grammar, filled)
    end
  end

  # An `/ask` that names no lead the character has is a plain question to the
  # person (#1079): "Brenna, who knows about the mine?" is `/say`, so she
  # answers it in a turn. A clarify would ask the player back about a lead.
  defp speech_unless_lead(%{verb: "/ask"} = ask, {menu, _answers, _text} = given) do
    if match?(%{type: :hook}, missing(ask, filled(ask, given))),
      do: Enum.find(menu.verbs, ask, &(&1.verb == "/say")),
      else: ask
  end

  defp speech_unless_lead(grammar, _given), do: grammar

  defp built({rows, actor, text}, grammar, filled) do
    case missing(grammar, filled) do
      nil -> ok_command({rows, actor, text}, grammar, filled)
      %{type: :place} = arg -> fill_way_out({rows, actor, text}, grammar, {filled, arg})
      arg -> missing_clarify(grammar, arg, text)
    end
  end

  defp ok_command({rows, actor, text}, grammar, filled) do
    args = Map.new(filled, fn {arg, value} -> {Command.slot(arg.type), value} end)
    Seller.fill(rows, said({rows, actor}, grammar, {args, text}))
  end

  defp fill_way_out({rows, actor, text}, grammar, {filled, arg}) do
    place =
      Intent.way_out_text?(text) && Movement.way_out(Facts.world(rows), Facts.place(rows, actor))

    if is_binary(place),
      do: ok_command({rows, actor, text}, grammar, [{arg, place} | filled]),
      else: missing_clarify(grammar, arg, text)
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
    {who, typed} = Command.resolve(rows, :who, args[:who])

    %Command{
      verb: :say,
      grammar: grammar,
      actor: actor,
      words: String.trim(text),
      who: who,
      typed: if(typed, do: %{who: typed}, else: %{}),
      input: text
    }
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

  defp value(%{type: :words}, {_menu, _answers, text}), do: String.trim(text)

  defp value(arg, {menu, answers, _text}) do
    case Grammar.slot(arg.type) do
      nil -> nil
      :person -> answers[:person] || menu.person
      slot -> answers[slot]
    end
  end
end
