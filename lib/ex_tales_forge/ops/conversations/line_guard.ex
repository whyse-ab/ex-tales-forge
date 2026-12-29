defmodule TalesForge.Ops.Conversations.LineGuard do
  @moduledoc false

  alias TalesForge.Game
  alias TalesForge.Ops.Conversations.FactCheck

  @spec build_line(map(), String.t(), String.t()) :: map()
  def build_line(conversation, side, text) do
    setup = conversation.setups[side]
    guarded = Game.guard_prices(text, setup["name"], offers(conversation.setups))
    base = %{"side" => side, "speaker" => setup["id"], "name" => setup["name"], "text" => guarded}
    if guarded == text, do: base, else: Map.put(base, "original", text)
  end

  @spec flags(String.t(), map() | nil, [map()]) :: [String.t()]
  def flags(label, %{"original" => original}, offers) when is_binary(original) do
    Enum.map(FactCheck.check(original, offers), &corrected(label, &1))
  end

  def flags(label, %{"text" => text}, offers) do
    Enum.map(FactCheck.check(text, offers), &"#{label}: #{&1}")
  end

  def flags(_label, _line, _offers), do: []

  defp corrected(label, "Says " <> rest), do: "Corrected: #{label} says #{rest}"
  defp corrected(label, flag), do: "Corrected: #{label}: #{flag}"

  defp offers(setups) do
    for side <- ~w(a b),
        setup = setups[side],
        offer <- List.wrap(setup["data"]["stock"]),
        is_integer(offer["price_copper"]),
        do: Map.put(offer, "seller", setup["name"])
  end
end
