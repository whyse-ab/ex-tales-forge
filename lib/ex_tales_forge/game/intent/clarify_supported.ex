defmodule TalesForge.Game.Intent.Clarify.Supported do
  @moduledoc "Keeps only clarify readings that the player's words support (#1312)."

  alias TalesForge.Game.Intent.Clarify.Input
  alias TalesForge.Game.Intent.WayOut
  alias TalesForge.Game.Rules.Movement

  @spec keep([String.t()], Input.t()) :: [String.t()]
  def keep([first | rest], %{words: words, context: context}) do
    [first | Enum.reject(rest, &unsupported?(&1, words, context))]
  end

  def keep(phrases, _input), do: phrases

  defp unsupported?(phrase, words, context) do
    case String.replace_prefix(phrase, "go to ", "") do
      ^phrase -> false
      name -> place?(name, context) and not mentioned?(name, words, context)
    end
  end

  defp places(context), do: Map.get(context, "places") || %{}

  defp place?(name, context),
    do: Enum.any?(places(context), fn {_id, place} -> place["name"] == name end)

  defp mentioned?(name, words, context) do
    named = Enum.filter(places(context), fn {_id, place} -> place["name"] == name end)
    WayOut.way_out_text?(words) or Movement.names_place?(named, words)
  end
end
