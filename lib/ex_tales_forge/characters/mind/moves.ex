defmodule TalesForge.Characters.Mind.Moves do
  @moduledoc """
  The move kind of one mind step (#1231, #1235, decision 0116): from an
  explicit kind, from the structured facts, and from the gut-reaction tag.
  The structured facts are the floor: a softer tag never lowers a pressure,
  exposed or hostile move that the facts give.
  """

  @tags ~w(evidence public_pressure threat appeal_to_trust polite_inquiry bluff neutral)
  @kinds [:polite, :helpful, :neutral, :pressure, :exposed, :hostile]
  @pressing [:pressure, :exposed, :hostile]

  @typedoc "The move kind of one turn."
  @type kind :: :polite | :helpful | :neutral | :pressure | :exposed | :hostile

  @doc "The closed set of gut-reaction tags."
  @spec tags() :: [String.t()]
  def tags, do: @tags

  @doc "True when the kind is a pressure, exposed or hostile move."
  @spec pressing?(kind()) :: boolean()
  def pressing?(kind), do: kind in @pressing

  @doc """
  The move kind of this turn: an explicit `:kind`, else the structured-facts
  kind raised by the gut-reaction tag (`:gut`) when the tag is stronger.
  """
  @spec classify(map(), map()) :: kind()
  def classify(definition, move), do: definition |> classify_with_floor(move) |> elem(0)

  @doc """
  The move kind of this turn and whether the structured-facts floor kept it
  from being lowered by a softer gut-reaction tag.
  """
  @spec classify_with_floor(map(), map()) :: {kind(), boolean()}
  def classify_with_floor(_definition, %{kind: kind}) when kind in @kinds, do: {kind, false}

  def classify_with_floor(definition, move) do
    facts = facts_kind(definition, move)

    case gut_kind(definition, move) do
      nil -> {facts, false}
      gut -> stronger_with_floor(facts, gut)
    end
  end

  @doc "True when the move holds or shows an item that a posture of the definition names."
  @spec evidence?(map(), map()) :: boolean()
  def evidence?(definition, move) do
    definition |> postures() |> Enum.any?(&item_match?(&1["when"] || %{}, move))
  end

  @doc "True when a witness that a posture of the definition names is present."
  @spec witness?(map(), map()) :: boolean()
  def witness?(definition, move) do
    definition
    |> postures()
    |> Enum.any?(fn posture ->
      case get_in(posture, ["when", "witnesses_present"]) do
        slugs when is_list(slugs) -> any_in?(slugs, move[:witnesses])
        _other -> false
      end
    end)
  end

  @doc "True when every condition of a posture's `when` map holds for `facts`."
  @spec matches?(map(), map()) :: boolean()
  def matches?(conditions, facts), do: Enum.all?(conditions, fn {k, v} -> holds?(k, v, facts) end)

  defp postures(definition), do: definition |> Map.get("postures") |> List.wrap()

  defp facts_kind(definition, move) do
    evidence? = evidence?(definition, move)

    cond do
      evidence? and witness?(definition, move) -> :exposed
      evidence? -> :pressure
      move[:command] in [:say, :ask] -> :polite
      true -> :neutral
    end
  end

  # An `evidence` tag with no posture evidence item is pressure, not hard evidence.
  defp gut_kind(definition, move = %{gut: gut}) when gut in @tags do
    witness? = witness?(definition, move)
    items? = evidence?(definition, move)

    case gut do
      "threat" -> :hostile
      "evidence" when witness? and items? -> :exposed
      "public_pressure" when witness? -> :exposed
      tag when tag in ~w(evidence public_pressure bluff) -> :pressure
      "appeal_to_trust" -> :helpful
      "polite_inquiry" -> :polite
      "neutral" -> :neutral
    end
  end

  defp gut_kind(_definition, _move), do: nil

  # The facts floor: a pressure, exposed or hostile facts move stays at least
  # as strong as the facts give.
  defp stronger_with_floor(facts, gut) do
    if pressing?(facts) and rank(gut) < rank(facts), do: {facts, true}, else: {gut, false}
  end

  defp rank(:hostile), do: 3
  defp rank(:exposed), do: 2
  defp rank(:pressure), do: 1
  defp rank(_kind), do: 0

  defp item_match?(when_map, move) do
    held = List.wrap(move[:items]) ++ List.wrap(move[:shown_items])
    has_any = when_map["has_any_item"]
    shown_any = when_map["shown_any_item"]

    (is_list(has_any) and any_in?(has_any, held)) or
      (is_list(shown_any) and any_in?(shown_any, move[:shown_items]))
  end

  defp holds?("has_any_item", ids, facts),
    do: any_in?(ids, List.wrap(facts[:items]) ++ List.wrap(facts[:shown_items]))

  defp holds?("shown_any_item", ids, facts), do: any_in?(ids, facts[:shown_items])
  defp holds?("witnesses_present", slugs, facts), do: any_in?(slugs, facts[:witnesses])
  defp holds?("witnesses_absent", slugs, facts), do: not any_in?(slugs, facts[:witnesses])
  defp holds?("min_trust", min, facts), do: (facts[:trust] || 0.0) >= min
  defp holds?("max_trust", max, facts), do: (facts[:trust] || 0.0) <= max

  defp any_in?(wanted, have), do: Enum.any?(wanted, &(&1 in List.wrap(have)))
end
