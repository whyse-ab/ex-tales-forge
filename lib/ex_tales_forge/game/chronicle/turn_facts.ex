defmodule TalesForge.Game.Chronicle.TurnFacts do
  @moduledoc false

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Say
  alias TalesForge.Game.Turn.State

  @spec of(State.t()) :: {[Chronicle.row()], [Chronicle.row()]}
  def of(%State{chronicle: chronicle, facts: facts, session: session} = turn) do
    {before, spoken} =
      if Say.speech?(turn) do
        player = Cast.player(session.id)
        split(chronicle, player)
      else
        {chronicle, []}
      end

    {before, for(%{kind: "chronicle.fact"} = row <- spoken ++ facts, do: row)}
  end

  defp split(chronicle, player) do
    reversed = Enum.reverse(chronicle)

    index =
      Enum.find_index(
        reversed,
        &match?(%{kind: "chronicle.fact", payload: %{"fact" => "said", "speaker" => ^player}}, &1)
      )

    case index do
      nil ->
        {chronicle, []}

      i ->
        {before, [said | rest]} = Enum.split(chronicle, length(chronicle) - 1 - i)
        {before, [said | Enum.take_while(rest, &(&1.tick == said.tick))]}
    end
  end

  @spec movable([Chronicle.row()]) :: MapSet.t()
  def movable(rows) do
    for {id, %{"kind" => kind}} <- Facts.things(rows),
        kind in ["item", "container"],
        into: MapSet.new(),
        do: id
  end

  @spec changed?(State.t(), {[Chronicle.row()], [Chronicle.row()]}) :: boolean()
  def changed?(%State{} = turn, {_before, current}) do
    Enum.any?(
      current,
      &match?(%{payload: %{"fact" => f}} when f in ["purse", "spend", "earn"], &1)
    ) or
      moved_items?(turn, current)
  end

  defp moved_items?(turn, current) do
    if Enum.any?(current, &match?(%{payload: %{"fact" => "at"}}, &1)) do
      items = movable(State.rows(turn))

      Enum.any?(current, fn
        %{payload: %{"fact" => "at", "thing" => thing}} -> MapSet.member?(items, thing)
        _ -> false
      end)
    else
      false
    end
  end
end
