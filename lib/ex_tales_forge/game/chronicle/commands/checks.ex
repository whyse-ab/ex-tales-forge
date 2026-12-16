defmodule TalesForge.Game.Chronicle.Commands.Checks do
  @moduledoc """
  The checks and fact builders that the command modules of
  `TalesForge.Game.Chronicle.Commands` share. A check returns `:ok`, a value,
  or `{:refused, reason}`. Pure: nothing here writes.
  """

  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.World.Coins

  @doc "The person `word` names among the people `actor` perceives, or a refusal."
  @spec person([Facts.row()], String.t(), String.t()) ::
          {:ok, String.t()} | {:refused, String.t()}
  def person(rows, actor, word) do
    case Facts.resolve(rows, Facts.perceived(rows, actor).people, word) do
      nil -> {:refused, "you see no #{word} here"}
      person -> {:ok, person}
    end
  end

  @doc "The item `word` names among what `actor` carries, and how many move."
  @spec carried([Facts.row()], String.t(), {String.t(), :all | pos_integer()}) ::
          {:ok, String.t(), pos_integer()} | {:refused, String.t()}
  def carried(rows, actor, {word, want}) do
    ids = Enum.map(Facts.inventory(rows, actor), & &1.id)

    case Facts.resolve(rows, ids, word) do
      nil -> {:refused, "you carry no #{word}"}
      item -> with {:ok, n} <- amount(rows, {item, actor, want}), do: {:ok, item, n}
    end
  end

  @doc "The holder that the stock of `seller` moves from and to: its stock container, or `seller` when it has none."
  @spec stock_holder([Facts.row()], String.t()) :: String.t()
  def stock_holder(rows, seller), do: Containers.stock_container(rows, seller) || seller

  @doc """
  The item `word` names among the stock of the seller and what the seller
  sells, so a sold-out item is refused for no stock.
  """
  @spec stocked([Facts.row()], String.t(), String.t()) ::
          {:ok, String.t()} | {:refused, String.t()}
  def stocked(rows, seller, word) do
    ids = Enum.map(Facts.stock(rows, seller), & &1.id)

    case Facts.resolve(rows, ids, word) || Facts.resolve(rows, Facts.sold(rows, seller), word) do
      nil -> {:refused, "#{Facts.name(rows, seller)} has no #{word}"}
      item -> {:ok, item}
    end
  end

  @doc "How many of `item` the seller has, when the buyer wants `want`."
  @spec stock([Facts.row()], String.t(), {String.t(), :all | pos_integer()}) ::
          {:ok, pos_integer()} | {:refused, String.t()}
  def stock(rows, seller, {item, want}) do
    case amount(rows, {item, stock_holder(rows, seller), want}) do
      {:ok, n} ->
        {:ok, n}

      {:refused, _reason} ->
        {:refused, "#{Facts.name(rows, seller)} has no #{Facts.name(rows, item)}"}
    end
  end

  @doc "How many move from the stack of `item` at `place`: all of it, or `want`."
  @spec amount([Facts.row()], {String.t(), term(), :all | pos_integer()}) ::
          {:ok, pos_integer()} | {:refused, String.t()}
  def amount(rows, {item, place, want}) do
    have = Facts.quantity(rows, item, place)

    cond do
      have == 0 -> {:refused, "there is no #{Facts.name(rows, item)}"}
      want == :all -> {:ok, have}
      want > have -> {:refused, "there are only #{have} #{Facts.name(rows, item)}"}
      true -> {:ok, want}
    end
  end

  @doc "A buy or an offer with no number is for one (decision 0028)."
  @spec one(:all | pos_integer()) :: pos_integer()
  def one(:all), do: 1
  def one(n), do: n

  @doc "Refuses a price that is nil or not positive."
  @spec priced([Facts.row()], {String.t(), String.t()}, integer() | nil) ::
          :ok | {:refused, String.t()}
  def priced(rows, {npc, item}, price) when is_nil(price) or price <= 0,
    do: {:refused, "#{Facts.name(rows, npc)} does not sell #{Facts.name(rows, item)}"}

  def priced(_rows, _who, _price), do: :ok

  @doc "Refuses when `who` has less than `copper` in the purse."
  @spec coin([Facts.row()], {String.t(), integer()}, String.t()) :: :ok | {:refused, String.t()}
  def coin(rows, {who, copper}, reason) do
    if Facts.purse(rows, who) < copper, do: {:refused, reason}, else: :ok
  end

  @doc "`n` of `item` move from `from` to `to`: the two `at` facts."
  @spec move([Facts.row()], {String.t(), pos_integer()}, {term(), term()}) :: [map()]
  def move(rows, {item, n}, {from, to}) do
    [
      at(item, from, Facts.quantity(rows, item, from) - n),
      at(item, to, Facts.quantity(rows, item, to) + n)
    ]
  end

  defp at(item, holder, n),
    do: %{"fact" => "at", "thing" => item, "place" => holder, "quantity" => n}

  @doc "`copper` moves from `from` to `to`: the two `purse` facts."
  @spec pay([Facts.row()], {String.t(), String.t()}, integer()) :: [map()]
  def pay(rows, {from, to}, copper) do
    [
      purse_fact(from, change(Facts.purse(rows, from), -copper)),
      purse_fact(to, change(Facts.purse(rows, to), copper))
    ]
  end

  @doc """
  The copper of a purse after `delta` copper, through the coin helpers:
  change across coin types, for example 3 copper from 1 silver, leaves 7.
  """
  @spec change(integer(), integer()) :: integer()
  def change(copper, delta) when delta < 0,
    do: Coins.coin_total_copper(Coins.deduct_coins(%{"copper" => copper}, -delta))

  def change(copper, delta),
    do: Coins.coin_total_copper(Coins.add_coins(%{"copper" => copper}, delta))

  @doc "The `purse` fact of `who` with `copper`."
  @spec purse_fact(String.t(), integer()) :: map()
  def purse_fact(who, copper), do: %{"fact" => "purse", "who" => who, "copper" => copper}

  @doc "The words for the whole stack (the axe), or for a part of it (2 axe)."
  @spec what([Facts.row()], {String.t(), pos_integer()}, :all | pos_integer()) :: String.t()
  def what(rows, {item, _n}, :all), do: "the #{Facts.name(rows, item)}"
  def what(rows, {item, n}, _want), do: some(rows, item, n)

  @doc "The words for one item (the axe), or for a number of them (2 axe)."
  @spec some([Facts.row()], String.t(), pos_integer()) :: String.t()
  def some(rows, item, 1), do: "the #{Facts.name(rows, item)}"
  def some(rows, item, n), do: "#{n} #{Facts.name(rows, item)}"

  @doc "The open offer to `actor`, or a refusal."
  @spec open_offer([Facts.row()], String.t()) :: {:ok, Facts.offer()} | {:refused, String.t()}
  def open_offer(rows, actor) do
    case Offers.open(rows, actor) do
      nil -> {:refused, "no offer is open"}
      offer -> {:ok, offer}
    end
  end

  @doc "The fact that closes `offer`."
  @spec close_offer(Facts.offer()) :: map()
  def close_offer(offer), do: %{"fact" => "offer", "to" => offer.to, "open" => false}
end
