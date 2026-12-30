defmodule TalesForge.Game.Chronicle.Commands.Drop do
  @moduledoc "`/drop <item>` and `/drop <amount>`: the actor puts items or coins on the ground here."

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Checks
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Exchange
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.World

  @behaviour Grammar

  @impl true
  def grammar,
    do:
      Grammar.new("/drop", "Drop an item or coins you carry on the ground.", [
        Grammar.arg(:item, :item_or_coins)
      ])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, %Command{what: {:coins, copper}}) do
    ground = Facts.place(rows, actor)

    exchange = %Exchange{
      holder_a: actor,
      out_a: %{coins: copper},
      holder_b: ground,
      out_b: %{}
    }

    with {:ok, facts} <- Exchange.commit(rows, actor, exchange) do
      {:ok, facts, "You drop #{World.money(copper)}."}
    end
  end

  def run(rows, actor, %Command{what: {want, _item}} = command) do
    with {:ok, item, n} <- Checks.carried(rows, actor, command) do
      ground = Facts.place(rows, actor)

      exchange = %Exchange{
        holder_a: actor,
        out_a: %{items: %{item => n}},
        holder_b: ground,
        out_b: %{}
      }

      with {:ok, facts} <- Exchange.commit(rows, actor, exchange) do
        {:ok, facts, "You drop #{Checks.what(rows, {item, n}, want)}."}
      end
    end
  end
end
