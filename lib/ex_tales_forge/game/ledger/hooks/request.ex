defmodule TalesForge.Game.Ledger.Hooks.Request do
  @moduledoc """
  The hook commands of the fact ledger (#899): `/leads`, `/ask` and the NPC
  move `offer_lead <hook>`. `TalesForge.Game.Ledger` and
  `TalesForge.Game.Ledger.Commands` route every other command.
  """

  alias TalesForge.Game.Ledger.Allowed
  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Ledger.Hooks
  alias TalesForge.Game.Ledger.Layers

  @doc "`/leads`: the hooks `actor` was offered, read from the `hook.offered` facts. Books nothing."
  @spec leads([Facts.row()], String.t()) :: String.t()
  def leads(rows, actor) do
    case Hooks.leads(rows, actor) do
      [] -> "You have no leads yet."
      leads -> "Your leads: " <> Enum.map_join(leads, " ", &"- #{&1.text}")
    end
  end

  @doc "Parses `/ask <person words> about <hook words>`."
  @spec ask(String.t()) :: {:ok, {:ask, String.t(), String.t()}} | :error
  def ask(input) do
    with ["/ask" | rest] <- input |> String.downcase() |> String.split(),
         {[_ | _] = person, ["about", _ | _] = about} <- Enum.split_while(rest, &(&1 != "about")) do
      {:ok, {:ask, Enum.join(person, " "), about |> tl() |> Enum.join(" ")}}
    else
      _ -> :error
    end
  end

  @doc """
  Checks the NPC move `offer_lead <hook>` of `actor`: the NPC offers a hook it
  knows to the player `character`. The hook must be an `offer_lead` target of
  the allowed commands (the merged layers). The engine books `hook.offered`.
  """
  @spec offer_lead([Facts.row()], {String.t(), String.t()}, String.t()) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def offer_lead(rows, {actor, character}, hook) do
    cond do
      hook not in Hooks.known(rows, actor) ->
        {:refused, "#{Facts.name(rows, actor)} does not know the lead #{hook}"}

      hook not in Layers.Hooks.offerable(Allowed.allowed(rows, actor, character)) ->
        {:refused, "#{Facts.name(rows, character)} was already offered the lead #{hook}"}

      true ->
        fact = %{
          "fact" => "hook.offered",
          "character" => character,
          "hook" => hook,
          "npc" => actor
        }

        {:ok, [fact], "#{Facts.name(rows, actor)} offers the lead #{hook}."}
    end
  end
end
