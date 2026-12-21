defmodule TalesForge.Game.Chronicle.Command.Line do
  @moduledoc """
  Renders a chronicle command struct to its eval command line and to the
  display and turn action for `/ask` and `/say` turns. Pure.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names

  @units [{"gold", 500}, {"silver", 10}, {"copper", 1}]

  @doc """
  The command line of `command` on `rows`. A slash command (`input` starts
  with `/` or `'`) is its input, trimmed and in lower case. A `/say` line
  names its `who` and leaves the words out (`/say to brenna holt`), or is
  `/say` when `who` is nil. The line does not check the world. A command from
  free text is the verb, then each slot in the grammar's order with its
  preposition, with the slot words as Jev answered them. A slot with no value
  stays out.
  """
  @spec line([Facts.row()], struct()) :: String.t()
  def line(_rows, %{verb: :say, who: nil}), do: "/say"
  def line(rows, %{verb: :say, who: who}), do: "/say to " <> Facts.word(rows, who)

  def line(_rows, %{grammar: nil, verb: verb}), do: verb_text(verb)

  def line(rows, %{grammar: grammar} = command) do
    Enum.reduce(grammar.args, grammar.verb, &(&2 <> phrase(&1, shown(rows, command, &1))))
  end

  @doc """
  The command line the turn of `/ask` or `/say` plays. A slash `/say` or `'`
  keeps the typed line. Free-text `/say` keeps the player's own trimmed prose.
  Any other command with a target person hides the canonical name when the
  actor does not know them (`TalesForge.Game.Chronicle.Names.knows?/3`).
  """
  @spec turn_line([Facts.row()], struct(), String.t()) :: String.t()
  def turn_line(_rows, %{verb: :say, input: <<lead, _::binary>>} = c, _text)
      when lead in [?/, ?'],
      do: c.input

  def turn_line(_rows, %{verb: :say}, text), do: String.trim(text)

  def turn_line(rows, %{who: who} = command, _text) when is_binary(who) do
    if who in Facts.people(rows) and not Names.knows?(rows, command.actor, who) do
      shown = Names.shown(rows, command.actor, who)
      line(rows, %{command | typed: Map.put(command.typed, :who, shown)})
    else
      line(rows, command)
    end
  end

  def turn_line(rows, command, _text), do: line(rows, command)

  defp typed(%{typed: typed} = command, slot),
    do: Map.get(typed, slot, Map.fetch!(command, slot))

  defp shown(rows, command, %{type: :person}), do: command.who && word(rows, command, :who)

  defp shown(_rows, command, %{type: :hook}),
    do: command.about && typed(command, :about)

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

  defp coins(copper) do
    {unit, size} = Enum.find(@units, fn {_unit, size} -> rem(copper, size) == 0 end)
    n = div(copper, size)
    "#{n} #{unit}#{if n > 1, do: "s", else: ""}"
  end

  defp slash?(%{input: <<lead, _::binary>>}) when lead in [?/, ?'], do: true
  defp slash?(_command), do: false

  defp verb_text(:offer_lead), do: "offer_lead"
  defp verb_text(verb), do: "/" <> (verb |> Atom.to_string() |> String.replace("_", " "))

  defp phrase(_arg, nil), do: ""
  defp phrase(%{prep: nil}, value), do: " " <> value
  defp phrase(%{prep: prep}, value), do: " #{prep} #{value}"
end
