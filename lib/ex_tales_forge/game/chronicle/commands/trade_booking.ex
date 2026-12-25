defmodule TalesForge.Game.Chronicle.Commands.TradeBooking do
  @moduledoc """
  The facts and the line that a trade in a `/say` books (#989, #1138, #983):
  an offer, a buy, a payment or a gift of coins. All coin math is copper,
  and the lines say amounts in the fewest coins (`World.money/1`, decision
  0081). A buy and a payment use the one settle path (`Commands.Accept`).
  """

  alias TalesForge.Game.Chronicle.Commands.Accept
  alias TalesForge.Game.Chronicle.Commands.Checks
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Pricing
  alias TalesForge.World

  @typedoc "A reply to trade words (`Commands.PriceQuestion.reply/3`)."
  @type reply ::
          {:offer, String.t()} | {:buy, String.t()} | {:pay, pos_integer()} | :inventory | nil

  @doc """
  The rows and the added words of the `reply` of `listener` to `speaker`
  (`PriceQuestion.reply/3`). A refused trade books no rows.
  """
  @spec book([Facts.row()], {String.t(), String.t()}, reply()) ::
          {[map()], String.t()}
  def book(rows, who, reply), do: rows |> booked(who, reply) |> said()

  defp booked(rows, {speaker, listener}, {:offer, item}) do
    case offer(rows, {listener, speaker}, item) do
      %{"copper" => copper} = offer ->
        {:ok, [offer],
         "#{Facts.name(rows, listener)} offers the #{Facts.name(rows, item)} for #{World.money(copper)}."}

      nil ->
        nil
    end
  end

  defp booked(rows, {speaker, listener}, {:buy, item}) do
    case Offers.open(rows, speaker) do
      %{seller: ^listener, item: ^item} = open ->
        Accept.settle(rows, speaker, open)

      _other ->
        Accept.sale(
          rows,
          speaker,
          {listener, item, 1, Pricing.price(rows, {listener, speaker}, item)}
        )
    end
  end

  defp booked(rows, {speaker, listener}, {:pay, copper}) do
    case Offers.open(rows, speaker) do
      %{seller: ^listener, copper: price} = open when copper >= price ->
        Accept.settle(rows, speaker, open)

      %{seller: ^listener, copper: price} ->
        {:refused, "the price is #{World.money(price)}, not #{World.money(copper)}"}

      _no_offer ->
        gift(rows, {speaker, listener}, copper)
    end
  end

  defp booked(_rows, _who, _reply), do: nil

  @doc """
  The open `offer` fact of `seller` to `to` for one `item`, at the stock
  price, or nil when the seller has no price for it.
  """
  @spec offer([Facts.row()], {String.t(), String.t()}, String.t()) :: map() | nil
  def offer(rows, {seller, to}, item) do
    if copper = Pricing.price(rows, {seller, to}, item) do
      %{
        "fact" => "offer",
        "seller" => seller,
        "to" => to,
        "item" => item,
        "quantity" => 1,
        "copper" => copper
      }
    end
  end

  defp gift(rows, {giver, to}, copper) do
    with :ok <- Checks.coin(rows, {giver, copper}, "you have too little coin") do
      {:ok, Checks.pay(rows, {giver, to}, copper),
       "You give #{World.money(copper)} to #{Facts.name(rows, to)}."}
    end
  end

  defp said({:ok, facts, line}), do: {facts, " " <> line}
  defp said({:refused, reason}), do: {[], " No trade: #{reason}."}
  defp said(nil), do: {[], ""}
end
