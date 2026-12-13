defmodule TalesForge.Turn.Checks.StateFacts do
  @moduledoc """
  The character's own state as plain facts for the GM (card 1): how to refer
  to them, the coins and the pack, so a question such as "what does my pack
  contain?" is answered from the sheet, and narration uses he or she (or the
  name, when sex is not set). Pure; rendered by
  `TalesForge.AI.Prompt.Sections.StateFacts`.

  The sex line is static for the session. It still lives here, with the other
  facts, in the existing `:turn` section (coins and the pack change).

      iex> character = %{"name" => "Gav", "sex" => "male", "coins" => %{"copper" => 12}, "inventory" => [%{"id" => "rope", "name" => "rope"}]}
      iex> TalesForge.Turn.Checks.StateFacts.lines(TalesForge.Turn.Checks.StateFacts.build(character))
      ["The player character Gav is a man (he/him).", "Coins: 0g 1s 2c", "Pack: rope"]
  """

  alias TalesForge.Turn.Checks.StateFacts.{Pack, Who}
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

defmodule TalesForge.Turn.Checks.StateFacts.Pack do
  @moduledoc """
  The coins and pack facts on `TalesForge.Turn.Checks.StateFacts`.
  """

  alias TalesForge.Game.PlayPanel

  @doc "One fact as text: the coins (`0g 1s 2c`) or the pack (`rope, torch (3)` or `empty`)."
  @spec fact(TalesForge.Turn.Checks.StateFacts.t(), :coins | :pack) :: String.t()
  def fact(%{coins: coins}, :coins), do: PlayPanel.format_coins(coins)
  def fact(%{inventory: []}, :pack), do: "empty"
  def fact(%{inventory: items}, :pack), do: Enum.map_join(items, ", ", &item/1)

  defp item(%{"name" => name, "quantity" => 1}), do: name
  defp item(%{"name" => name, "quantity" => n}), do: "#{name} (#{n})"
end

defmodule TalesForge.Turn.Checks.StateFacts.Who do
  @moduledoc """
  The short, static fact that tells the play GM how to refer to the character.
  With a name and a sex it is `The player character Gav is a man (he/him).`
  or `… is a woman (she/her).`. When sex is not set it is
  `The player character is Gav.`, with no sex claim. With no name there is
  no line (that cannot happen after Begin).
  """

  alias TalesForge.Characters.Creation.Sex

  @doc """
  The fact line for a world-state character map, or `nil` when there is no name.

      iex> alias TalesForge.Turn.Checks.StateFacts.Who
      iex> Who.line(%{"name" => "Gav", "sex" => "male"})
      "The player character Gav is a man (he/him)."
      iex> Who.line(%{"name" => "Gav", "sex" => "female"})
      "The player character Gav is a woman (she/her)."
      iex> Who.line(%{"name" => "Gav"})
      "The player character is Gav."
      iex> Who.line(%{})
      nil
  """
  @spec line(map()) :: String.t() | nil
  def line(character) do
    case name(character) do
      nil -> nil
      name -> line_for(Sex.of_definition(character), name)
    end
  end

  defp line_for("male", name), do: "The player character #{name} is a man (he/him)."
  defp line_for("female", name), do: "The player character #{name} is a woman (she/her)."
  defp line_for(_unset, name), do: "The player character is #{name}."

  defp name(%{"name" => name}) when is_binary(name) do
    case String.trim(name) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp name(_character), do: nil
end
