defmodule TalesForge.Game.Resolution.Goods do
  @moduledoc """
  Goods and coin on the board step (`TalesForge.Game.Resolution`, #920):
  a spend, a wage, a training fee, and the refusal of a goods action that
  has no chronicle command. Each chronicle request is booked on the turn
  (`TalesForge.Game.Turn.State.book/2`), and the turn writes its facts once,
  at the end (#930).
  """

  require Logger

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Rules.Catalogue
  alias TalesForge.Game.Turn.State

  @no_command "goods move only by a command: /buy, /sell, /give, /drop, /pick up or /offer"

  # A spend is a chronicle spend to the person paid. Another goods action has
  # no chronicle command here, so the engine refuses it (#920).
  @doc false
  @spec goods(map(), map()) :: {map(), term(), map()}
  def goods(world, %{handler: %{handler: h}, player_action: pa} = board)
      when h in ["inventory", "give"] do
    action = pa.action

    case action.action_type do
      :spend ->
        chronicle(world, board, spend(world, board, action))

      _goods ->
        chronicle(world, board, {:refuse, :actor, pa.overall_intent || "", @no_command})
    end
  end

  def goods(world, %{} = board), do: {world, nil, board}

  defp spend(world, %{session: session, player_action: pa}, action) do
    copper = (action.parameters || %{})["amount_copper"]
    payee = action.target in List.wrap(world["present_npcs"]) && person(session.id, action.target)

    cond do
      not (is_integer(copper) and copper > 0) ->
        {:refuse, :actor, pa.overall_intent || "", "the payment names no amount"}

      payee in [nil, false] ->
        {:refuse, :actor, pa.overall_intent || "", "nobody here takes that payment"}

      true ->
        {:spend, :actor, copper, payee, pa.overall_intent}
    end
  end

  # Books one chronicle request of the acting character (`:actor` in `request`
  # becomes its chronicle id) on the turn, and gives the world with its goods
  # from the chronicle rows the turn sees, the result (the engine's reply, or
  # its refusal) and the board with the turn.
  defp chronicle(world, %{session: session, turn: turn} = board, request) do
    player = Chronicle.Cast.player(session.id)
    {reply, turn} = State.book(turn, put_elem(request, 1, player))
    board = %{board | turn: turn}

    case reply do
      {:ok, reply} ->
        {Chronicle.Cast.put_goods(world, State.rows(turn), player), {:ok, %{applied: [reply]}},
         board}

      {:refused, reason} ->
        {world, {:error, reason}, board}
    end
  end

  # The chronicle id of the person `slug`: the row id of the character.
  defp person(session_id, slug) do
    case Characters.get(session_id, slug) do
      %{row: %{id: id}} -> id
      nil -> nil
    end
  end

  # The training fee goes from the character to the trainer on the fact
  # chronicle (#920).
  @doc false
  @spec pay_fees(map(), [map()], map()) :: {map(), map()}
  def pay_fees(world, improvements, %{session: session} = board) do
    Enum.reduce(improvements, {world, board}, fn
      %{"fee_copper" => fee, "trainer_npc_id" => trainer}, {world, board} ->
        request = {:spend, :actor, fee, person(session.id, trainer), "training"}
        {world, _result, board} = chronicle(world, board, request)
        {world, board}

      _attempt, acc ->
        acc
    end)
  end

  # Catalogue v2 (JEV_CATALOGUE_V2): work and equip
  # (TalesForge.Game.Rules.Catalogue). A wage is a chronicle earning. Other
  # handlers pass through.
  @doc false
  @spec catalogue({map(), term()}, map()) :: {map(), term(), map()}
  def catalogue(
        {world, traded},
        %{session: session, handler: %{handler: h} = handler} = board
      )
      when h in ["work", "equip"] do
    act = %Catalogue.Act{handler: handler, text: board.player_action.overall_intent || ""}

    case Catalogue.apply(world, act) do
      {:error, reason} = error ->
        Logger.info("catalogue skipped session=#{session.id} reason=#{reason}")
        {world, error, board}

      {:ok, %{applied: [%{"kind" => "wage", "copper" => pay}]}} ->
        chronicle(world, board, {:earn, :actor, pay, "work"})

      result ->
        {world, result || traded, board}
    end
  end

  def catalogue({world, traded}, %{} = board), do: {world, traded, board}
end
