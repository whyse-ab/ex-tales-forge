defmodule TalesForge.ChronicleMenu do
  @moduledoc """
  Test helper for Jev's menu (`TalesForge.Game.Chronicle.Allowed.commands/3`):
  if some slot answers on the menu build a command line
  (`TalesForge.Game.Chronicle.Command.line/2`).
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Talk.Read

  @doc """
  True when slot answers from the options of `menu` build `line` for `actor` on `rows`.
  To keep the check fast, it tries only the verbs that start `line` and the
  options whose text is in `line`.
  """
  @spec line?([map()], String.t(), map(), String.t()) :: boolean()
  def line?(rows, actor, menu, line) do
    text = String.downcase(line)

    menu.verbs
    |> Enum.filter(&(line == "none" or String.starts_with?(text, String.downcase(&1.verb))))
    |> Enum.any?(fn grammar ->
      grammar.args
      |> Enum.map(&Grammar.slot(&1.type))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Enum.reduce([%{verb: grammar.verb}], fn slot, answers ->
        for a <- answers, v <- [nil | options(menu, slot, text)], do: Map.put(a, slot, v)
      end)
      |> Enum.any?(fn answers ->
        case Read.command({rows, actor, menu}, "", answers) do
          {:ok, command} -> Command.line(rows, command) == line
          _clarify_or_none -> line == "none"
        end
      end)
    end)
  end

  defp options(menu, slot, text) do
    menu.slots
    |> Map.get(slot, [])
    |> Enum.filter(&String.contains?(text, String.downcase(to_string(&1))))
  end
end
