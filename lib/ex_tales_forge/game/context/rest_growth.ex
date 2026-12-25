defmodule TalesForge.Game.Context.RestGrowth do
  @moduledoc """
  The rest growth section of the GM prompt (`TalesForge.Game.Context.rest_growth_section/1`).
  """

  @growth_hint "If it fits, show it in a line (a steadier grip, a surer word); " <>
                 "never say \"you learned\" or name levels, points or numbers.\n"

  @spec section(map()) :: String.t() | nil
  def section(context) do
    growth = Map.get(context, :rest_growth) || %{}

    improved =
      for %{"improved" => true, "skill" => skill} <- Map.get(growth, :attempts, []),
          uniq: true,
          do: skill_words(skill)

    pending = Enum.map(Map.get(growth, :needs_reflection, []), &skill_words/1)

    if growth[:now], do: growth_now_section(improved), else: rest_lines(improved, pending)
  end

  defp growth_now_section([]), do: nil

  defp growth_now_section(improved) do
    "## Growth: what that failure taught\n" <>
      "That failure taught their body something. They are a little surer at: " <>
      Enum.join(improved, ", ") <>
      ".\n" <> @growth_hint
  end

  defp rest_lines([], []), do: nil

  defp rest_lines(improved, pending) do
    lines = slept(improved) ++ Enum.map(pending, &reflect/1)
    "## Rest: what sank in\n" <> Enum.join(lines, "\n") <> "\n" <> @growth_hint
  end

  defp slept([]), do: []

  defp slept(improved),
    do: [
      "While the character slept, past failures sank in. They wake a little surer at: " <>
        Enum.join(improved, ", ") <> "."
    ]

  defp reflect(skill),
    do:
      "Their #{skill} has outgrown simple practice; they need to reflect on it " <>
        "(think it over, practise or study it deliberately, or train with someone better)."

  defp skill_words(skill), do: String.replace(to_string(skill), "_", " ")
end
