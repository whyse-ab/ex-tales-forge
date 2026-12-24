defmodule TalesForge.Characters.Mind.Observation do
  @moduledoc """
  One plain-English observation for the player's dossier when trust shifts
  sharply in one turn (#1238, decision 0116).

  A sharp shift is a trust drop of `0.15` or more in one turn, or trust
  crossing `0.3` or `0.6` upward. Uses only the character's name and plain
  prose: no digits, no strategy names, no posture ids, no mood labels and no
  secret. Pure.
  """

  alias TalesForge.Characters.Mind

  @doc "Builds the one-line dossier observation for `deltas` and `name`, or nil."
  @spec for_deltas(Mind.deltas(), String.t()) :: String.t() | nil
  def for_deltas(%{changed?: false}, _name), do: nil

  def for_deltas(%{trust_before: before, trust: after_trust, move_kind: kind}, name)
      when is_binary(name) and name != "" do
    drop = Float.round(before - after_trust, 4)

    cond do
      drop >= 0.15 -> drop_line(kind, name)
      before < 0.6 and after_trust >= 0.6 -> "#{name} spoke with open ease as you talked."
      before < 0.3 and after_trust >= 0.3 -> "#{name} seemed to loosen up as you talked."
      true -> nil
    end
  end

  def for_deltas(_deltas, _name), do: nil

  defp drop_line(:hostile, name), do: "#{name} pulled back sharply at your words."
  defp drop_line(:exposed, name), do: "#{name} stiffened when pressed in front of others."
  defp drop_line(_kind, name), do: "#{name} went cold when pressed."
end
