defmodule TalesForge.Game.Chronicle.Talk.Narration.Text do
  @moduledoc """
  The chronicle narrator input as text (#1030). When the command picks up
  items, the text has the INT reasoning cue and the item appearances (#1201).
  Memory rows are bookkeeping for What you remember, so the text omits them.
  Pure.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Skills
  alias TalesForge.Game.Context.Clues
  alias TalesForge.Game.Context.Reasoning

  @doc """
  The items that the new facts `facts` move to `actor` (#1201), with the
  catalogue appearance (`Clues.items/2`) and the INT of `actor`, or nil when
  the command picks up no item.
  """
  @spec clues([Facts.row()], [Facts.row()], String.t()) :: %{items: [map()], int: term()} | nil
  def clues(facts, rows, actor) do
    ids =
      for %{payload: %{"fact" => "at", "thing" => t, "place" => ^actor} = at} <- facts,
          Map.get(at, "quantity", 1) > 0,
          do: t

    case Clues.items(rows, ids) do
      [] -> nil
      items -> %{items: items, int: Skills.sheet(rows, actor)["stats"]["INT"]}
    end
  end

  @doc "The narrator input `narration` as text."
  @spec text(map()) :: String.t()
  def text(narration) do
    """
    Character: #{narration.actor}
    Engine outcome: #{outcome(narration.outcome)}
    New facts:
    #{Enum.map_join(told(narration.facts), "\n", &"- #{&1.kind}: #{Jason.encode!(&1.payload)}")}
    The character sees items: #{Enum.join(narration.perceives.items, ", ")}
    The character sees people, one per line:
    #{Enum.map_join(narration.perceives.people, "\n", &"- #{&1}")}
    """ <>
      seller_line(narration.seller) <>
      clues_text(Map.get(narration, :clues)) <>
      refusal_place(Map.get(narration, :place))
  end

  # A memory row is bookkeeping for What you remember. The narrator does not get it.
  defp told(facts), do: Enum.reject(facts, &match?(%{payload: %{"fact" => "memory"}}, &1))

  defp clues_text(nil), do: ""

  defp clues_text(%{items: items, int: int}),
    do: "#{Reasoning.cue(int)}\n#{Clues.section(%{clues: items})}\n"

  defp seller_line(nil), do: ""
  defp seller_line(seller), do: "The seller who serves the character: #{seller}\n"

  defp refusal_place(place) when is_binary(place),
    do:
      "The current place: #{place}\nNarrate this refusal in the current place, with only the people listed above. Invent no corridor, chamber or other place, and move no character.\n"

  defp refusal_place(_place), do: ""

  defp outcome({:refused, reason}), do: "refused: #{reason}"
  defp outcome({_status, text}), do: text
end
