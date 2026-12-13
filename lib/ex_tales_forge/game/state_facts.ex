defmodule TalesForge.Game.StateFacts do
  @moduledoc """
  The character's own state as plain facts for the GM (card 1): how to refer
  to them, the coins and the pack, so a question such as "what does my pack
  contain?" is answered from the sheet, and narration uses he or she (or the
  name, when sex is not set). Pure; rendered by
  `TalesForge.AI.Prompt.Sections.StateFacts`.

  The sex line is static for the session. It still lives here, with the other
  facts, in the existing `:turn` section (coins and the pack change).

      iex> character = %{"name" => "Gav", "sex" => "male", "coins" => %{"copper" => 12}, "inventory" => [%{"id" => "rope", "name" => "rope"}]}
      iex> TalesForge.Game.StateFacts.lines(TalesForge.Game.StateFacts.build(character))
      ["The player character Gav is a man (he/him).", "Coins: 0g 1s 2c", "Pack: rope"]
  """

  alias TalesForge.Game.StateFacts.{Pack, Who}
  alias TalesForge.Turn.Trade.Inventory

  defstruct coins: %{}, inventory: [], who: nil

  @type t :: %__MODULE__{coins: map(), inventory: [map()], who: String.t() | nil}

  @doc "The facts of a world-state character map."
  @spec build(map()) :: t()
  def build(character) do
    %__MODULE__{
      coins: Map.get(character, "coins") || %{},
      inventory: Inventory.normalize_items(Map.get(character, "inventory") || []),
      who: Who.line(character)
    }
  end

  @doc "One line per fact."
  @spec lines(t()) :: [String.t()]
  def lines(facts) do
    rest = ["Coins: " <> fact(facts, :coins), "Pack: " <> fact(facts, :pack)]
    if facts.who, do: [facts.who | rest], else: rest
  end

  @doc "One fact as text: the coins (`0g 1s 2c`) or the pack (`rope, torch (3)` or `empty`)."
  @spec fact(t(), :coins | :pack) :: String.t()
  def fact(facts, kind), do: Pack.fact(facts, kind)
end
