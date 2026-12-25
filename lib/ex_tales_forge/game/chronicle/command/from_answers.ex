defmodule TalesForge.Game.Chronicle.Command.FromAnswers do
  @moduledoc """
  Builds a `TalesForge.Game.Chronicle.Command` from Jev's slot answers for
  free text (#995, #1061). Pure.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Command.FromAnswers.Assemble
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Commands.Seller
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.ItemWords
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Rules.Movement

  @doc """
  The `Command` that Elixir builds from the slot `answers` of Jev
  (`%{verb: "/give", person: "brenna", item: "axe"}`) for the free `text` of
  `character` on `rows`, with Jev's `menu`: `{:ok, command}`, `{:clarify, reason}`
  when a required argument has no answer, or nil when the verb is none or
  not offered.
  """
  @spec build({[Facts.row()], String.t(), map()}, String.t(), map()) ::
          {:ok, Command.t()} | {:clarify, map()} | nil
  def build({rows, character, menu}, text, answers) do
    with grammar when is_map(grammar) <- Enum.find(menu.verbs, &(&1.verb == answers[:verb])) do
      chosen = speech_unless_lead(grammar, {menu, answers, text})
      grammar = travel_first(chosen, {menu, answers, text}, {rows, character})

      filled =
        ItemWords.adjust_pick_up(
          {rows, character, text},
          grammar,
          filled(grammar, {menu, answers, text})
        )

      built({rows, character, text}, grammar, filled)
    end
  end

  # An `/ask` that names no lead the character has is a plain question to the
  # character (#1079): "Brenna, who knows about the mine?" is `/say`, so she
  # answers it in a turn. A clarify would ask the player back about a lead.
  defp speech_unless_lead(%{verb: "/ask"} = ask, {menu, _answers, _text} = given) do
    if match?(%{type: :hook}, missing(ask, filled(ask, given))),
      do: Enum.find(menu.verbs, ask, &(&1.verb == "/say")),
      else: ask
  end

  defp speech_unless_lead(grammar, _given), do: grammar

  # Route a compound travel-and-action turn to `/go` first (#1202): Jev
  # answers a place, `/go` is offered, the chosen non-`/go` verb requires a
  # character, Jev answers no character, and the place is a known place other
  # than the character's place.
  defp travel_first(%{verb: verb} = grammar, {menu, answers, _text}, {rows, character})
       when verb != "/go" do
    go = Enum.find(menu.verbs, &(&1.verb == "/go"))

    if go != nil and is_binary(answers[:place]) and answers[:person] == nil and
         needs_character?(grammar) and elsewhere?(rows, character, answers[:place]),
       do: go,
       else: grammar
  end

  defp travel_first(grammar, _answers, _who), do: grammar

  defp needs_character?(grammar),
    do: Enum.any?(grammar.args, &(&1.type == :person and not &1.optional))

  # True when the place words name a known place other than the character's place.
  defp elsewhere?(rows, character, words) do
    places = Movement.places(Facts.world(rows))
    wanted = words |> String.downcase() |> String.trim() |> String.replace_prefix("the ", "")

    named =
      Enum.find(Map.keys(places), fn id ->
        wanted in Movement.terms(id, Map.get(places, id, %{}))
      end)

    named != nil and named != Facts.place(rows, character)
  end

  defp built({rows, character, text}, grammar, filled) do
    case missing(grammar, filled) do
      nil -> ok_command({rows, character, text}, grammar, filled)
      %{type: :place} = arg -> fill_way_out({rows, character, text}, grammar, {filled, arg})
      arg -> missing_clarify(grammar, arg, text)
    end
  end

  defp ok_command({rows, character, text}, grammar, filled) do
    args = Map.new(filled, fn {arg, value} -> {Command.slot(arg.type), value} end)
    Seller.fill(rows, Assemble.command({rows, character}, grammar, {args, text}))
  end

  defp fill_way_out({rows, character, text}, grammar, {filled, arg}) do
    place =
      Intent.way_out_text?(text) &&
        Movement.way_out(Facts.world(rows), Facts.place(rows, character))

    if is_binary(place),
      do: ok_command({rows, character, text}, grammar, [{arg, place} | filled]),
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

  defp value(%{type: :words}, {_menu, _answers, text}), do: String.trim(text)

  defp value(arg, {menu, answers, _text}) do
    case Grammar.slot(arg.type) do
      nil -> nil
      :person -> answers[:person] || menu.person
      slot -> answers[slot]
    end
  end
end
