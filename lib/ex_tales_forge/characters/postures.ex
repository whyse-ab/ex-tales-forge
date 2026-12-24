defmodule TalesForge.Characters.Postures do
  @moduledoc """
  Load-time validation for a character definition's optional `postures` list
  (#1224, decision 0115). Per-turn posture picking lives in
  `TalesForge.Characters.Mind` (decision 0116).

  Each posture has an `id`, a `when` map of conditions (all must hold), a
  `maslow` level, 1–3 `concerns`, a `stance` sentence, and an optional
  `strategy` from the closed set of Mind strategies.

  `validate!/2` raises `ArgumentError` naming the source for a malformed
  `postures` list, so a bad adventure fails at load time.
  """

  alias TalesForge.Characters.Psyche

  @levels Psyche.maslow_levels()
  @when_keys ~w(has_any_item shown_any_item witnesses_present witnesses_absent min_trust max_trust)
  @list_keys ~w(has_any_item shown_any_item witnesses_present witnesses_absent)
  @strategies ~w(deny deflect obfuscate stall test threaten_quietly bargain confess leave)

  @doc "The closed set of valid strategy names."
  @spec strategies() :: [String.t()]
  def strategies, do: @strategies

  @doc "Checks the optional `postures` list of `definition` and raises `ArgumentError` naming `source`."
  @spec validate!(map(), term()) :: :ok
  def validate!(definition, source) when is_map(definition) do
    case Map.get(definition, "postures") do
      nil -> :ok
      postures when is_list(postures) -> Enum.each(postures, &validate_posture!(&1, source))
      other -> fail!(source, "postures must be a list, got #{inspect(other)}")
    end
  end

  defp validate_posture!(%{} = posture, source) do
    unless is_binary(posture["id"]) and posture["id"] != "",
      do: fail!(source, "each posture needs a non-empty id, got #{inspect(posture["id"])}")

    where = {source, posture["id"]}
    validate_when!(Map.get(posture, "when", %{}), where)
    validate_maslow!(posture["maslow"], where)
    validate_concerns!(posture["concerns"], where)
    validate_stance!(posture["stance"], where)
    validate_strategy!(posture["strategy"], where)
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

  defp validate_strategy!(nil, _where), do: :ok
  defp validate_strategy!(strategy, _where) when strategy in @strategies, do: :ok

  defp validate_strategy!(strategy, {source, id}) do
    fail!(
      source,
      "posture #{id}: strategy must be one of #{Enum.join(@strategies, ", ")}, got #{inspect(strategy)}"
    )
  end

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
