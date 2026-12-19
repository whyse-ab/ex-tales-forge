defmodule TalesForge.Game.Chronicle.Commands.Seller do
  @moduledoc """
  The seller of a `/buy` with no person named (#1094, decision 0082). Pure.

  The engine names the seller only when exactly one person here fits:

    * the one person here who stocks the item;
    * else, when nobody here stocks it, the one person here who trades.

  In all other cases the buy is a clarify on `:person`, and the reason
  lists the names of the people here who stock the item (`:options`).
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Facts

  @doc """
  The `command` on `rows` with its seller: `{:ok, command}`, or
  `{:clarify, reason}` when no one seller fits. A command that is not a
  `/buy` with no person stays as it is.
  """
  @spec fill([Facts.row()], Command.t()) :: {:ok, Command.t()} | {:clarify, Grammar.reason()}
  def fill(rows, %Command{verb: :buy, who: nil, what: {_want, item}, actor: actor} = command) do
    here = Facts.perceived(rows, actor).people -- [actor]
    stockers = Enum.filter(here, &stocks?(rows, &1, item))

    case {stockers, Enum.filter(here, &trades?(rows, &1))} do
      {[one], _traders} -> {:ok, %{command | who: one}}
      {[], [one]} -> {:ok, %{command | who: one}}
      {many, _traders} -> {:clarify, reason(rows, command, many)}
    end
  end

  def fill(_rows, command), do: {:ok, command}

  defp stocks?(rows, npc, item),
    do: item in Enum.map(Facts.stock(rows, npc), & &1.id) or item in Facts.sold(rows, npc)

  defp trades?(rows, npc), do: Facts.stock(rows, npc) != [] or Facts.sold(rows, npc) != []

  defp reason(rows, command, stockers) do
    {_want, word} = Command.typed(command, :what)

    %{
      verb: "buy",
      argument: :person,
      problem: :missing,
      given: String.split(to_string(word)),
      options: Enum.map(stockers, &Facts.name(rows, &1))
    }
  end
end
