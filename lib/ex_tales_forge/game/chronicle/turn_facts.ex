defmodule TalesForge.Game.Chronicle.TurnFacts do
  @moduledoc false

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Say
  alias TalesForge.Game.Turn.State
  alias TalesForge.World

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

  defp movable(rows) do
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

  @spec ending({State.t(), map()}, {[Chronicle.row()], String.t(), String.t() | nil}) ::
          String.t()
  def ending({turn, context}, {rows, me, player}) do
    spoken =
      TalesForge.Game.CharacterVoice.Speaker.this_turn(
        context.npc_hooks.ask,
        Names.shown(rows, me, player)
      )

    String.trim(spoken) <> "\n\n" <> section(turn, {me, player})
  end

  @spec section(State.t(), {String.t(), String.t() | nil}) :: String.t()
  def section(%State{} = turn, {me, player}) do
    {before, current} = parts = of(turn)
    rows = State.rows(turn)
    ctx = %{rows: rows, items: movable(rows), me: me, player: player}
    lines = lines(current, before, ctx)

    "## What happened this turn\n" <> Enum.join(lines ++ [summary(changed?(turn, parts))], "\n")
  end

  defp lines(current, before, ctx) do
    {lines, _seen} =
      Enum.reduce(current, {[], before}, fn row, {acc, seen} ->
        {[describe(row.payload, seen, ctx) | acc], seen ++ [row]}
      end)

    for line <- Enum.reverse(lines), is_binary(line), do: "- " <> line
  end

  defp summary(true), do: "Base your reply only on these facts."

  defp summary(false),
    do:
      "No coins moved and no items were served, given, taken, dropped, or consumed. " <>
        "Offer items only in words."

  defp describe(%{"fact" => "said", "speaker" => speaker}, _seen, %{me: me, player: player} = ctx) do
    cond do
      speaker == player -> "said: the character spoke to you."
      speaker == me -> "said: you spoke."
      true -> "said: #{label(speaker, ctx)} spoke."
    end
  end

  defp describe(%{"fact" => "at", "thing" => thing, "place" => place} = at, seen, ctx) do
    if MapSet.member?(ctx.items, thing) do
      old = Facts.quantity(seen, thing, place)
      new = Map.get(at, "quantity", 1)
      item(Facts.name(ctx.rows, thing), {new - old, place}, ctx)
    else
      nil
    end
  end

  defp describe(%{"fact" => "purse", "who" => who, "copper" => copper}, seen, ctx)
       when who == ctx.me or who == ctx.player do
    delta = copper - Facts.purse(seen, who)
    purse(delta, who, ctx)
  end

  defp describe(_payload, _seen, _ctx), do: nil

  defp item(_name, {0, _place}, _ctx), do: nil

  defp item(name, {delta, "gone"}, _ctx) when delta > 0,
    do: "#{abs(delta)} × #{name} was used up."

  defp item(name, {delta, place}, ctx) when delta > 0,
    do: "#{delta} × #{name} moved to #{label(place, ctx)}."

  defp item(name, {delta, place}, ctx),
    do: "#{abs(delta)} × #{name} left #{label(place, ctx)}."

  defp purse(0, _who, _ctx), do: nil

  defp purse(delta, who, ctx) when delta > 0,
    do: "#{subject(who, ctx)} received #{World.money(delta)}."

  defp purse(delta, who, ctx), do: "#{subject(who, ctx)} paid #{World.money(-delta)}."

  defp subject(who, %{me: who}), do: "you"
  defp subject(who, ctx), do: label(who, ctx)

  defp label(nil, _ctx), do: "another place"
  defp label(who, %{me: who}), do: "you"
  defp label(who, %{player: who}), do: "the character"

  defp label(id, ctx) do
    case List.keyfind(Facts.things(ctx.rows), id, 0) do
      {_, %{"kind" => "person"}} ->
        if Names.knows?(ctx.rows, ctx.me, id),
          do: Facts.name(ctx.rows, id),
          else: "another person"

      {_, %{"name" => name}} ->
        name

      nil ->
        place = Enum.find(Facts.facts(ctx.rows, "place"), &(&1["id"] == id))
        (place && place["name"]) || String.replace(to_string(id), "_", " ")
    end
  end
end
