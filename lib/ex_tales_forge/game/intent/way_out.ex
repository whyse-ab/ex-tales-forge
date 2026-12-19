defmodule TalesForge.Game.Intent.WayOut do
  @moduledoc """
  Plain-English way-out phrases ("step outside", "go outside", "leave",
  "leave the inn", "leave the village") resolved via `Movement.way_out/2`
  (#1061). Pure.
  """

  alias TalesForge.Game.Actions.IntentExtraction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Rules.Movement

  @move_verbs ~r/\b(go|goes|going|head|heads|heading|walk|walks|walking|travel|move|moving|enter|enters|leave|leaves|leaving|step|steps|stepping|run|runs|proceed|return|returns|returning|set off|set out|make (?:my|our) way|lead the way|follow|climb|climbs|descend|hike|hurry|stride|strides|cross|seek|find|join|visit|approach|approaches|press on|push on|continue|slip out|duck out)\b/iu
  @way_out ~r/\b(?:leave|leaves|leaving|exit|exits|quit) (?:the )?(?:inn|tavern|common room|place|building|bar|village|settlement|town|room|smithy|forge|cottage|yard|mine|shaft)\b|\b(?:take my leave|step(?:s|ping)? out(?:side)?|head(?:s|ing)? out(?:side)?|go(?:es|ing)? out(?:side)?|walk(?:s|ing)? out(?:side)?|slip(?:s|ping)? out|duck(?:s|ing)? out|out of the inn|push(?:es|ing)? (?:open )?the (?:inn )?door)\b|^\s*(?:i\s+)?(?:leave|leaves|leaving|exit|exits)(?:\s+(?:here|now))?\s*[.!?]*\s*$/iu
  @way_out_after_verb ~r/\b(?:outside|out the door|for the door|through the door|out into|out the back)\b/iu
  @verb_reach 60

  @doc ~s(True when `text` is a way-out phrase such as "step outside", "go outside" or "leave".)
  @spec way_out_text?(String.t() | nil) :: boolean()
  def way_out_text?(text) when is_binary(text), do: matches?(text, String.downcase(text))
  def way_out_text?(_text), do: false

  @doc "True when `text` / `lowered` matches a way-out phrase."
  @spec matches?(String.t(), String.t()) :: boolean()
  def matches?(text, lowered) do
    Regex.match?(@way_out, text) or
      @way_out_after_verb
      |> Regex.scan(lowered, return: :index)
      |> Enum.any?(fn [{pos, _}] -> verb_before?(lowered, pos) end)
  end

  @doc "The parent place when `text` is a way-out phrase and the current place has a way out."
  @spec destination(String.t() | nil, map()) :: String.t() | nil
  def destination(text, context) when is_binary(text) and is_map(context) do
    if way_out_text?(text),
      do: Movement.way_out(movement_world(context), context["location_id"]),
      else: nil
  end

  def destination(_text, _context), do: nil

  @doc """
  When `extraction` is a move with no destination and its text is a way-out
  phrase with a parent place, sets that destination and drops `needs_clarification`.
  """
  @spec resolve(IntentExtraction.t(), map()) :: IntentExtraction.t()
  def resolve(%IntentExtraction{} = extraction, context) when is_map(context) do
    primary =
      Enum.at(extraction.actions, extraction.primary_index) || List.first(extraction.actions)

    with %SingleAction{action_type: :move, target: nil} <- primary,
         place when is_binary(place) <- destination(extraction.overall_intent, context) do
      updated = %SingleAction{primary | target: place}
      actions = List.replace_at(extraction.actions, extraction.primary_index, updated)
      %IntentExtraction{extraction | actions: actions, needs_clarification: false}
    else
      _other -> extraction
    end
  end

  @doc "Normalizes a move action: spot walk, parent way-out target, or plain words."
  @spec normalize_move(SingleAction.t(), map()) :: SingleAction.t()
  def normalize_move(%SingleAction{action_type: :move} = action, context) do
    words = action.target || context["overall_intent"]

    if spot?(words, context),
      do: spot_action(action, words),
      else: fill_target(action, words, context)
  end

  def normalize_move(action, _context), do: action

  defp spot_action(action, words) do
    %SingleAction{
      action
      | action_type: :other,
        target: nil,
        parameters: Map.put(action.parameters || %{}, "walk_to", words)
    }
  end

  defp spot?(words, %{"spot_names" => %{} = names}) when is_binary(words),
    do: match?({:ok, _item}, TalesForge.World.spot_among(names, words))

  defp spot?(_words, _context), do: false

  defp fill_target(%SingleAction{target: nil} = action, words, context) do
    case destination(words, context) do
      place when is_binary(place) -> %SingleAction{action | action_type: :other, target: place}
      nil -> %SingleAction{action | action_type: :other}
    end
  end

  defp fill_target(action, _words, _context), do: %SingleAction{action | action_type: :other}

  defp verb_before?(lowered, pos) do
    start = max(pos - @verb_reach, 0)
    Regex.match?(@move_verbs, binary_part(lowered, start, pos - start))
  end

  defp movement_world(context) do
    %{"locations" => Map.get(context, "places") || %{}}
    |> Map.merge(Map.take(context, ["features"]))
  end
end
