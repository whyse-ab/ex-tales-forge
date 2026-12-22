defmodule TalesForge.Game.Resolution.FrontMemories do
  @moduledoc """
  Earned memories of front moves (#1173, decision 0104). After the world-sim
  tick, each front move with a public fact books one `memory` fact on the
  turn (`TalesForge.Game.Chronicle.Memories.front/3`). A hidden move books none.
  """

  alias TalesForge.Game.Chronicle.Memories

  @doc "The board `result` with its `:turn` booked by `book/2` for the tick `:sim`."
  @spec book(map()) :: map()
  def book(%{turn: turn, sim: sim} = result), do: %{result | turn: book(turn, sim)}

  @doc "The turn `turn` with a memory for each front move of the tick `sim`. A turn of nil stays nil."
  @spec book(map() | nil, map()) :: map() | nil
  def book(nil, _sim), do: nil

  def book(turn, %{fronts: fronts, applied: applied}) do
    fronts = Map.new(fronts, &{&1.front_id, &1})

    for %{id: id, move: move} <- applied, front = fronts[id], reduce: turn do
      acc ->
        %{acc | facts: acc.facts ++ Memories.front(acc.chronicle ++ acc.facts, ref(front), move)}
    end
  end

  defp ref(%{front_id: id, definition: definition}),
    do: %{id: id, name: definition["name"] || id, definition: definition}
end
