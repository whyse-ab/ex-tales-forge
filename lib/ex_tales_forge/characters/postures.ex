defmodule TalesForge.Characters.Postures do
  @moduledoc """
  The active posture of one character (#1224): a data-driven shift of its
  Maslow level, concerns and stance, picked from the optional `postures`
  list of its definition by live Chronicle facts.

  Each posture has an `id`, a `when` map of conditions (all must hold), a
  `maslow` level, 1–3 `concerns` and a `stance` sentence. The conditions:

    * `has_any_item`: one of these item ids is in the scene (the character
      sees it or carries it, or the player carries or shows it);
    * `shown_any_item`: the player carries or shows one of these item ids;
    * `witnesses_present`: one of these character slugs is at the place;
    * `witnesses_absent`: none of these character slugs is at the place;
    * `min_trust`: the trust of the character toward the player is at least this;
    * `max_trust`: the trust of the character toward the player is at most this.

  `pick/2` takes the first posture whose conditions hold. When none holds,
  or the definition has no postures, it gives the default posture: the
  definition's own `maslow` and `concerns`, with no stance. Pure: the facts
  come in as a map `%{items: ids, shown_items: ids, witnesses: slugs, trust: number}`.

  `validate!/2` raises `ArgumentError` naming the source for a malformed
  `postures` list, so a bad adventure fails at load time.
  """

  alias TalesForge.Characters.Psyche

  @levels Psyche.maslow_levels()
  @when_keys ~w(has_any_item shown_any_item witnesses_present witnesses_absent min_trust max_trust)
  @list_keys ~w(has_any_item shown_any_item witnesses_present witnesses_absent)

  @typedoc "The live Chronicle facts of one scene, from the character's side."
  @type facts :: %{
          optional(:items) => [String.t()],
          optional(:shown_items) => [String.t()],
          optional(:witnesses) => [String.t()],
          optional(:trust) => number()
        }

  @typedoc "The active posture: its id, Maslow level, concerns and stance (nil for the default)."
  @type posture :: %{
          id: String.t(),
          maslow: String.t() | nil,
          concerns: [map()],
          stance: String.t() | nil
        }

  @doc "The first posture of `definition` that `facts` meets, else the default posture."
  @spec pick(map(), facts()) :: posture()
  def pick(definition, facts) when is_map(definition) do
    validate!(definition, "character definition")

    definition
    |> Map.get("postures")
    |> List.wrap()
    |> Enum.find(&matches?(&1["when"] || %{}, facts))
    |> posture(definition)
  end

  @doc """
  The mind levers of the sheet for the active posture: OCEAN, the posture's
  `maslow` and concern texts, and, for a matched posture, its id and
  `stance`. A matched posture's first concern focus replaces the stored
  concern focus, so the default hidden posture does not contradict it.
  """
  @spec levers(map(), {facts() | nil, number()}) :: map()
  def levers(definition, {facts, trust}) when is_map(definition) do
    posture = pick(definition, Map.put(facts || %{}, :trust, trust))

    %{
      "ocean" => definition["ocean"] || get_in(definition, ["motivations", "personality_traits"]),
      "maslow" => posture.maslow,
      "concerns" => Enum.map(posture.concerns, & &1["text"])
    }
    |> put_posture(posture)
  end

  defp put_posture(sheet, %{id: "default"}), do: sheet

  defp put_posture(sheet, posture) do
    sheet
    |> Map.put("posture", posture.id)
    |> Map.put("stance", posture.stance)
    |> put_focus(posture.concerns |> List.first(%{}) |> Map.get("focus"))
  end

  defp put_focus(sheet, nil), do: sheet
  defp put_focus(sheet, focus), do: Map.put(sheet, "concern_focus", focus)

  @doc "Checks the optional `postures` list of `definition` and raises `ArgumentError` naming `source`."
  @spec validate!(map(), term()) :: :ok
  def validate!(definition, source) when is_map(definition) do
    case Map.get(definition, "postures") do
      nil -> :ok
      postures when is_list(postures) -> Enum.each(postures, &validate_posture!(&1, source))
      other -> fail!(source, "postures must be a list, got #{inspect(other)}")
    end
  end

  defp posture(nil, definition) do
    %{
      id: "default",
      maslow: definition["maslow"],
      concerns: List.wrap(definition["concerns"]),
      stance: nil
    }
  end

  defp posture(found, _definition) do
    %{
      id: found["id"],
      maslow: found["maslow"],
      concerns: found["concerns"],
      stance: found["stance"]
    }
  end

  defp matches?(conditions, facts) do
    Enum.all?(conditions, fn {key, value} -> holds?(key, value, facts) end)
  end

  defp holds?("has_any_item", ids, facts),
    do: any_in?(ids, List.wrap(facts[:items]) ++ List.wrap(facts[:shown_items]))

  defp holds?("shown_any_item", ids, facts), do: any_in?(ids, facts[:shown_items])
  defp holds?("witnesses_present", slugs, facts), do: any_in?(slugs, facts[:witnesses])
  defp holds?("witnesses_absent", slugs, facts), do: not any_in?(slugs, facts[:witnesses])
  defp holds?("min_trust", min, facts), do: (facts[:trust] || 0) >= min
  defp holds?("max_trust", max, facts), do: (facts[:trust] || 0) <= max

  defp any_in?(wanted, have), do: Enum.any?(wanted, &(&1 in List.wrap(have)))

  defp validate_posture!(%{} = posture, source) do
    unless is_binary(posture["id"]) and posture["id"] != "",
      do: fail!(source, "each posture needs a non-empty id, got #{inspect(posture["id"])}")

    where = {source, posture["id"]}
    validate_when!(Map.get(posture, "when", %{}), where)
    validate_maslow!(posture["maslow"], where)
    validate_concerns!(posture["concerns"], where)
    validate_stance!(posture["stance"], where)
  end

  defp validate_posture!(other, source),
    do: fail!(source, "each posture must be a map, got #{inspect(other)}")

  defp validate_maslow!(maslow, _where) when maslow in @levels, do: :ok

  defp validate_maslow!(maslow, {source, id}) do
    fail!(
      source,
      "posture #{id}: maslow must be one of #{Enum.join(@levels, ", ")}, got #{inspect(maslow)}"
    )
  end

  defp validate_stance!(stance, _where) when is_binary(stance) and stance != "", do: :ok

  defp validate_stance!(_stance, {source, id}),
    do: fail!(source, "posture #{id}: stance must be one non-empty sentence")

  defp validate_concerns!(concerns, where)
       when is_list(concerns) and concerns != [] and length(concerns) <= 3 do
    Enum.each(concerns, &validate_concern!(&1, where))
  end

  defp validate_concerns!(concerns, {source, id}) do
    fail!(
      source,
      "posture #{id}: concerns must be a list of 1-#{Psyche.max_concerns()}, got #{inspect(concerns)}"
    )
  end

  defp validate_when!(conditions, where) when is_map(conditions) do
    Enum.each(conditions, fn {key, value} -> validate_condition!(key, value, where) end)
  end

  defp validate_when!(other, {source, id}),
    do: fail!(source, "posture #{id}: when must be a map, got #{inspect(other)}")

  defp validate_condition!(key, value, {source, id}) when key in @list_keys do
    unless is_list(value) and value != [] and Enum.all?(value, &is_binary/1),
      do:
        fail!(
          source,
          "posture #{id}: #{key} must be a non-empty list of ids, got #{inspect(value)}"
        )
  end

  defp validate_condition!(key, value, {source, id}) when key in ~w(min_trust max_trust) do
    unless is_number(value),
      do: fail!(source, "posture #{id}: #{key} must be a number, got #{inspect(value)}")
  end

  defp validate_condition!(key, _value, {source, id}) do
    fail!(
      source,
      "posture #{id}: unknown when condition #{inspect(key)}, use one of #{Enum.join(@when_keys, ", ")}"
    )
  end

  defp validate_concern!(%{"text" => text} = concern, {source, id})
       when is_binary(text) and text != "" do
    case Map.get(concern, "priority") do
      nil ->
        :ok

      p when is_integer(p) and p in 1..10 ->
        :ok

      p ->
        fail!(
          source,
          "posture #{id}: concern priority must be an integer 1-10, got #{inspect(p)}"
        )
    end
  end

  defp validate_concern!(concern, {source, id}),
    do:
      fail!(source, "posture #{id}: each concern needs a non-empty text, got #{inspect(concern)}")

  defp fail!(source, message), do: raise(ArgumentError, "#{source}: #{message}")
end
