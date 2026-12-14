defmodule TalesForge.Game.Checks.SelfCheck do
  @moduledoc """
  A question about the player's own state ("how many coins do I have?",
  "what does my pack contain?") and its answer from the sheet facts
  (`TalesForge.Game.Checks.StateFacts`), so the GM states it as the narrator
  (h-qa13, h-qa16).

  Only coins and the pack for now. `asks/1` is the narrow text fallback: it
  matches a few first-person phrasings and misses rather than misfires, so a
  question about an NPC's stock or a debt is left to the GM.

      iex> TalesForge.Game.Checks.SelfCheck.asks("What does my pack contain?")
      [:pack]
      iex> TalesForge.Game.Checks.SelfCheck.asks("Marta, what's in your stock?")
      []
      iex> facts = TalesForge.Game.Checks.StateFacts.build(%{"coins" => %{"copper" => 12}})
      iex> TalesForge.Game.Checks.SelfCheck.resolve(facts, [:coins])
      %TalesForge.Game.Checks.SelfCheck.Result{coins: "no gold, 1 silver, 2 copper", pack: nil}
  """

  alias TalesForge.Game.Checks.SelfCheck.Words
  alias TalesForge.Game.Checks.StateFacts

  defmodule Result do
    @moduledoc "The answer to a self-check: the text of each fact asked, `nil` when not asked."
    defstruct coins: nil, pack: nil

    @type t :: %__MODULE__{coins: String.t() | nil, pack: String.t() | nil}
  end

  @typedoc "What a self-check asks about."
  @type ask :: :coins | :pack

  @money "(?:coins?|money|gold|silver|copper)"
  @purse "(?:coins?|money|purse|coin ?purse|coin pouch|gold|silver)"
  @bag "(?:pack|backpack|bag|satchel|knapsack|rucksack|inventory|pockets?)"
  @look "(?:check|search|look (?:in|into|through|at)|go through|rummage (?:in|through)|open)"

  @patterns [
    coins: [
      ~r/\bhow (?:much|many) #{@money}(?: pieces)? (?:do|did) i (?:have|got|carry|hold)\b/u,
      ~r/\bhow (?:much|many) #{@money} (?:have i got|am i carrying)\b/u,
      ~r/\b(?:count|recount|tally|#{@look}) my #{@purse}\b/u,
      ~r/\bhur (?:mycket|många) (?:pengar|mynt|guld|silver|koppar) har jag\b/u,
      ~r/\b(?:räknar|kollar) (?:mina pengar|mina mynt|min börs|min pung)\b/u
    ],
    pack: [
      ~r/\bwhat(?:'s| is| do i have| have i got| am i carrying| do i carry)? in my #{@bag}\b/u,
      ~r/\bwhat does my #{@bag} (?:contain|hold)\b/u,
      ~r/\bwhat am i carrying\b/u,
      ~r/\b#{@look} my #{@bag}\b/u,
      ~r/\b(?:list|show me) my (?:inventory|pack|belongings)\b/u,
      ~r/\bvad (?:har jag|finns) i (?:packningen|ryggsäcken|väskan|min packning|min ryggsäck|min väska)\b/u,
      ~r/\bvad bär jag på\b/u
    ]
  ]

  @labels %{[] => "none", [:coins] => "coins", [:pack] => "pack", [:coins, :pack] => "both"}
  @asks Map.new(@labels, fn {asks, label} -> {String.to_atom(label), asks} end)

  # The Jev question (JEV_SELF_CHECK=on), asked next to the manner.
  @question {"Does the player ask the narrator about their own coins or what they carry " <>
               "(not a question to someone in the scene)?",
             %{
               none:
                 "No: nothing about their own coins or pack, or a question about someone " <>
                   "else's goods, prices or debts.",
               coins: "Their own coins: how much money they have, or they count their purse.",
               pack: "Their own pack: what they carry, or they look through their own bag.",
               both: "Both their own coins and what they carry."
             }}

  @doc "What the text asks about the player's own state, in `[:coins, :pack]` order."
  @spec asks(String.t() | nil) :: [ask()]
  def asks(text) when is_binary(text) do
    text = text |> String.downcase() |> String.replace("’", "'")

    for {ask, patterns} <- @patterns, Enum.any?(patterns, &Regex.match?(&1, text)), do: ask
  end

  def asks(_text), do: []

  @doc """
  The answer to `asks` from the sheet `facts`, in words for the GM
  (`TalesForge.Game.Checks.SelfCheck.Words`).
  """
  @spec resolve(StateFacts.t(), [ask()]) :: Result.t()
  def resolve(%StateFacts{} = facts, asks) do
    Enum.reduce(asks, %Result{}, fn ask, result ->
      Map.put(result, ask, Words.fact(facts, ask))
    end)
  end

  @doc "The eval label of `asks`: `none`, `coins`, `pack` or `both`."
  @spec label([ask()]) :: String.t()
  def label(asks), do: Map.fetch!(@labels, asks)

  @doc "The Jev self-check question and its labels (`TalesForge.AI.Jev.Intent.Read`)."
  @spec question() :: {String.t(), %{atom() => String.t()}}
  def question, do: @question

  @doc "What a Jev label asks (`:none` is `[]`); `nil` for no answer."
  @spec from_label(atom() | nil) :: [ask()] | nil
  def from_label(label), do: Map.get(@asks, label)

  @doc "Every eval label."
  @spec labels() :: [String.t()]
  def labels, do: ~w(none coins pack both)
end

defmodule TalesForge.Game.Checks.SelfCheck.Words do
  @moduledoc """
  A self-check fact in words for the GM (`TalesForge.Game.Checks.SelfCheck`). The
  coins name a zero amount in words (`2 gold, 10 silver, no copper`, or
  `no coins`), not as `0c`: on playtest 6cb0391 the GM read `2g 10s 0c` as
  "a handful of copper" (h-qa16, h-qa19). The pack is the sheet's text
  (`TalesForge.Game.Checks.StateFacts.fact/2`).

      iex> facts = TalesForge.Game.Checks.StateFacts.build(%{"coins" => %{"gold" => 2, "silver" => 10}})
      iex> TalesForge.Game.Checks.SelfCheck.Words.fact(facts, :coins)
      "2 gold, 10 silver, no copper"
      iex> TalesForge.Game.Checks.SelfCheck.Words.fact(TalesForge.Game.Checks.StateFacts.build(%{}), :coins)
      "no coins"
  """

  alias TalesForge.Game.Checks.StateFacts
  alias TalesForge.Game.Trade.Inventory

  @doc "The fact `ask` of `facts` as text."
  @spec fact(StateFacts.t(), :coins | :pack) :: String.t()
  def fact(%StateFacts{coins: coins}, :coins), do: coins |> Inventory.normalize_coins() |> coins()
  def fact(facts, :pack), do: StateFacts.fact(facts, :pack)

  defp coins(%{"gold" => 0, "silver" => 0, "copper" => 0}), do: "no coins"

  defp coins(%{"gold" => gold, "silver" => silver, "copper" => copper}),
    do: Enum.map_join([gold: gold, silver: silver, copper: copper], ", ", &amount/1)

  defp amount({unit, 0}), do: "no #{unit}"
  defp amount({unit, n}), do: "#{n} #{unit}"
end
