defmodule TalesForge.Ops.Conversations.FactCheck do
  @moduledoc """
  Finds prices in conversation lines that differ from the stored offers.
  """

  alias TalesForge.Game.Chronicle.Commands.Grammar.Quantity
  alias TalesForge.World
  alias TalesForge.World.Coins

  @cues ~w(for costs cost charges charge price asks)
  @small_words ~w(a an the of and or to in on at with for)
  @amount ~r/(?<![\p{L}\p{N}])([\p{L}]+|[0-9]+)\s+(coppers?|silvers?|gold)(?![\p{L}\p{N}])/u

  @doc """
      iex> TalesForge.Ops.Conversations.FactCheck.check("two coppers for stew", [%{"name" => "Stew", "price_copper" => 5}])
      ["Says stew costs 2 copper; offer is 5 copper."]
  """
  @spec check(String.t() | nil, [map()]) :: [String.t()]
  def check(text, offers) when is_binary(text) do
    text
    |> String.downcase()
    |> String.split(~r/[.!?…\r\n]+/u, trim: true)
    |> Enum.flat_map(&sentence_flags(&1, offers))
    |> Enum.uniq()
  end

  def check(_text, _offers), do: []

  @spec offers(map() | nil) :: [map()]
  def offers(setups) when is_map(setups) do
    for side <- ~w(a b),
        offer <- stock(setups[side]),
        match?(%{"price_copper" => price} when is_integer(price), offer),
        do: offer
  end

  def offers(_setups), do: []

  defp stock(%{"data" => %{"stock" => stock}}) when is_list(stock), do: stock
  defp stock(_setup), do: []

  @spec rows(map()) :: [{map() | nil, map() | nil, [String.t()]}]
  def rows(%{left_conversation: left, right_conversation: right}) do
    left_offers = offers(left.setups)
    right_offers = offers(right.setups)

    for {l, r} <- pairs(left.lines, right.lines) do
      {l, r, side_flags({"Left", l}, left_offers) ++ side_flags({"Right", r}, right_offers)}
    end
  end

  defp side_flags({label, %{"text" => text}}, offers),
    do: Enum.map(check(text, offers), &"#{label}: #{&1}")

  defp side_flags(_line, _offers), do: []

  defp pairs([], []), do: []

  defp pairs(left, right) do
    [{List.first(left), List.first(right)} | pairs(Enum.drop(left, 1), Enum.drop(right, 1))]
  end

  defp sentence_flags(sentence, offers) do
    words = words(sentence)

    with true <- Enum.any?(words, &(&1 in @cues)),
         [_ | _] = amounts <- amounts(sentence) do
      for offer <- offers,
          name = matched(words, offer),
          is_binary(name),
          amount <- amounts,
          amount != offer["price_copper"] do
        "Says #{name} costs #{World.money(amount)}; offer is #{World.money(offer["price_copper"])}."
      end
    else
      _ -> []
    end
  end

  defp amounts(sentence) do
    for [_, count, unit] <- Regex.scan(@amount, sentence),
        n = quantity(count),
        is_integer(n) do
      Coins.coin_total_copper(%{String.trim_trailing(unit, "s") => n})
    end
  end

  defp quantity(word) when word in ["a", "an"], do: 1
  defp quantity("0"), do: 0
  defp quantity(word), do: Quantity.number(word)

  defp matched(sentence, offer) do
    name = words(offer["name"])
    keys = Enum.reject(name ++ words(offer["id"]), &(&1 in @small_words))

    if full_name?(sentence, name),
      do: Enum.join(name, " "),
      else: Enum.find(sentence, &(&1 in keys))
  end

  defp full_name?(_sentence, []), do: false

  defp full_name?(sentence, name) do
    String.contains?(
      " " <> Enum.join(sentence, " ") <> " ",
      " " <> Enum.join(name, " ") <> " "
    )
  end

  defp words(text) when is_binary(text) do
    Regex.scan(~r/[\p{L}\p{N}]+/u, String.downcase(text)) |> List.flatten()
  end

  defp words(_text), do: []
end
