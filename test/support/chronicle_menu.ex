defmodule TalesForge.ChronicleMenu do
  @moduledoc """
  Test helper for Jev's menu (`TalesForge.Game.Chronicle.Allowed.commands/3`):
  if some slot answers on the menu build a command line
  (`TalesForge.Game.Chronicle.Talk.Read.line/2`).
  """

  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Talk.Read

  @doc "True when slot answers from the options of `menu` build `line`."
  @spec line?(map(), String.t()) :: boolean()
  def line?(menu, line) do
    Enum.any?(menu.verbs, fn grammar ->
      grammar.args
      |> Enum.map(&Grammar.slot(&1.type))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Enum.reduce([%{verb: grammar.verb}], fn slot, answers ->
        for a <- answers, v <- [nil | Map.get(menu.slots, slot, [])], do: Map.put(a, slot, v)
      end)
      |> Enum.any?(&(Read.line(menu, &1) == {:ok, line}))
    end)
  end
end
