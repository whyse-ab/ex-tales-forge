defmodule TalesForge.Ops.CharacterTalk.Trace do
  @moduledoc """
  Formats the per-turn mind trace for `mix character.talk` Markdown and
  interactive REPL output (#1238, decision 0116).
  """

  @doc "One-block mind trace for a turn, or \"no mind step\" when none ran."
  @spec format(map() | nil) :: String.t()
  def format(nil), do: "no mind step"

  def format(%{deltas: d} = step) do
    gut =
      case step[:gut] do
        tag when is_binary(tag) -> tag
        _none -> "fallback (#{step[:gut_reason] || "none"})"
      end

    floor = if d.facts_floor?, do: " (facts floor)", else: ""
    witnesses = if d.witnesses == [], do: "none", else: Enum.join(d.witnesses, ", ")
    posture_witness = if d.posture_witness?, do: "yes", else: "no"
    evidence = if d.evidence?, do: "yes", else: "no"

    ([
       "gut: #{gut}",
       "move: #{d.move_kind}#{floor}",
       "trust: #{fmt_float(d.trust_before)} -> #{fmt_float(d.trust)}",
       "mood: #{d.mood_before} -> #{d.mood}",
       "posture: #{d.posture_before} -> #{d.posture_id}",
       "pressure: #{d.pressure} | strategy: #{d.strategy}",
       "witnesses: #{witnesses} (posture witness: #{posture_witness}) | evidence: #{evidence}"
     ] ++ roll_lines(d) ++ leave_lines(step) ++ interjection_lines(step))
    |> Enum.join("\n")
  end

  defp roll_lines(%{roll: %{skill: skill, outcome: outcome}}),
    do: ["roll: #{skill} #{outcome}"]

  defp roll_lines(_deltas), do: []

  defp leave_lines(%{leave: %{from_name: from, name: to}}), do: ["leave: #{from} -> #{to}"]
  defp leave_lines(%{leave: :stays}), do: ["leave: stays, no route"]
  defp leave_lines(_step), do: []

  defp interjection_lines(%{interjection: %{slug: slug}}), do: ["interjection: #{slug}"]
  defp interjection_lines(%{interjection: :cooldown}), do: ["interjection: none (cooldown)"]
  defp interjection_lines(_step), do: []

  @doc "REPL trace block."
  @spec block(map() | nil) :: String.t()
  def block(mind_step), do: "[trace]\n" <> format(mind_step) <> "\n"

  @doc "Markdown trace block."
  @spec markdown(map() | nil) :: String.t()
  def markdown(nil), do: "**Trace:** no mind step"
  def markdown(step), do: "**Trace:**\n\n```text\n" <> format(step) <> "\n```"

  defp fmt_float(value), do: :erlang.float_to_binary(value * 1.0, decimals: 2)
end
