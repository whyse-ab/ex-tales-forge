defmodule TalesForge.Game.Chronicle.Command.FromAnswers.Travel do
  @moduledoc """
  Routes a compound travel-and-action turn to `/go` first (#1202, #1249). Pure.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Rules.Movement

  @doc """
  The `/go` grammar when `grammar` is a non-`/go` verb, `/go` is offered,
  Jev `answers` a known place other than the place of `character` on `rows`,
  and either the #1202 rule holds (the chosen verb requires a character and
  Jev answers no character) or the free `text` explicitly asks to travel.
  Else `grammar`.
  """
  @spec first(map(), {map(), map(), String.t()}, {[Facts.row()], String.t()}) :: map()
  def first(%{verb: verb} = grammar, {menu, answers, text}, {rows, character})
      when verb != "/go" do
    go = Enum.find(menu.verbs, &(&1.verb == "/go"))

    if go != nil and is_binary(answers[:place]) and elsewhere?(rows, character, answers[:place]) and
         (target_away?(grammar, answers) or travel_text?(text)),
       do: go,
       else: grammar
  end

  def first(grammar, _answers, _who), do: grammar

  # The #1202 rule: the chosen verb requires a character and Jev answers no character.
  defp target_away?(grammar, answers), do: answers[:person] == nil and needs_character?(grammar)

  defp needs_character?(grammar),
    do: Enum.any?(grammar.args, &(&1.type == :person and not &1.optional))

  # Travel phrasing at the start of the text or of a clause ("go to", "head
  # back to", "enter"). A place that the text only mentions ("ask Osric about
  # the smithy") does not match.
  @clause ~S/(?:\A|[.!?;,]|\b(?:and|then|but)\b)\s*(?:(?:i|we|let's|please)\s+)?(?:now\s+)?/
  @travel ~r/#{@clause}(?:(?:go|goes|walk|walks|head|heads|travel|travels|move|moves|return|returns|run|hurry)(?:\s+(?:over|back|on|down|up|out))?\s+to\b|back\s+to\b|enter\b)/iu

  defp travel_text?(text) when is_binary(text), do: Regex.match?(@travel, text)
  defp travel_text?(_text), do: false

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
end
