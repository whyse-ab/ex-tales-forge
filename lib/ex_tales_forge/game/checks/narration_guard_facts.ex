defmodule TalesForge.Game.Checks.NarrationGuard.Facts do
  @moduledoc false

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Say
  alias TalesForge.Game.Chronicle.TurnFacts
  alias TalesForge.Game.Turn.State
  alias TalesForge.Items
  alias TalesForge.World.Coins

  @spec facts(State.t()) :: map()
  def facts(%State{} = turn) do
    board = turn.outcome.board
    clarify = clarify_map(turn)
    {stock, trader} = stock_and_trader(turn, board, clarify)

    %{
      clarify: turn.intent.clarify,
      record: Map.get(board, :outcome),
      balance: Coins.coin_total_copper(get_in(board.world, ["character", "coins"]) || %{}),
      stock: stock,
      speaker: listener_name(turn) || voice_name(turn),
      trader: trader,
      catalogue: Items.catalogue(),
      character: character?(turn),
      chronicle_changed: TurnFacts.changed?(turn, TurnFacts.of(turn))
    }
  end

  @spec character?(State.t()) :: boolean()
  def character?(%State{prompt: %{context: %{character_voice: npc}}}) when is_binary(npc),
    do: true

  def character?(%State{} = turn) do
    Say.speech?(turn) and not is_nil(listener_name(turn))
  end

  defp clarify_map(%State{intent: %{clarify: %{} = clarify}}), do: clarify
  defp clarify_map(_turn), do: %{}

  defp stock_and_trader(turn, board, clarify) do
    stock = Chronicle.Cast.stock(turn.session.id, List.wrap(board.world["present_npcs"]))
    speaker = if Map.has_key?(stock, clarify["npc_id"]), do: clarify["npc_id"]

    {inventory(stock, speaker),
     clarify["npc"] || trader_name(speaker || seller(stock), turn.cast)}
  end

  defp listener_name(%State{} = turn) do
    case Say.read(turn) do
      %{npc: npc} when is_binary(npc) -> trader_name(npc, turn.cast)
      _no_listener -> nil
    end
  end

  defp inventory(stock, nil), do: Enum.concat(Map.values(stock))
  defp inventory(stock, speaker), do: stock[speaker]

  defp seller(stock), do: Enum.find_value(stock, fn {id, items} -> items != [] && id end)

  defp trader_name(nil, _cast), do: nil
  defp trader_name(id, cast), do: (cast[id] && cast[id].name) || id

  defp voice_name(%State{prompt: %{context: %{character_voice: npc}}, cast: cast})
       when is_binary(npc),
       do: trader_name(npc, cast)

  defp voice_name(_turn), do: nil
end
