defmodule TalesForge.CharacterCreation.Adjustments.Net do
  @moduledoc """
  The net store of `TalesForge.CharacterCreation.Adjustments`: a delta per
  stat and an offset per trait, with no zero entries, so taps that cancel
  leave nothing and the store has at most six plus five entries. The stat
  deltas need not sum to zero: a raise spends a leftover point of the
  budget, a lower frees one.

  A draft saved before the sliders may hold `{:swap, from, to}` taps (a list
  from before slice 6) or a net whose stat deltas sum to zero (slice 6).
  `new/1` still reads both, a swap as a lower of `from` and a raise of `to`.
  The page no longer makes a swap.
  """

  alias TalesForge.CharacterCreation.Adjustments

  defstruct stats: %{}, ocean: %{}

  @typedoc "The net tweaks: a delta per stat and an offset per trait, no zero entries."
  @type t :: %__MODULE__{stats: %{String.t() => integer()}, ocean: %{String.t() => integer()}}

  @stats ~w(STR DEX CON INT WIS CHA)
  @traits ~w(openness conscientiousness extraversion agreeableness neuroticism)

  @doc "The six stats, in sheet order."
  @spec stats() :: [String.t()]
  def stats, do: @stats

  @doc "The five OCEAN traits, in sheet order."
  @spec traits() :: [String.t()]
  def traits, do: @traits

  @doc "True for a well-formed tap (a known stat or trait, a real move)."
  @spec valid?(term()) :: boolean()
  def valid?({kind, stat}) when kind in [:raise, :lower], do: stat in @stats
  def valid?({:nudge, trait, dir}), do: trait in @traits and dir in [:up, :down]
  def valid?(_other), do: false

  @doc "No tweaks."
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc """
  The net tweaks in `term`: already net (the struct, or the plain map a draft
  saved in slice 6 holds), or the ordered list a draft saved before that
  (each entry folded in, an old swap as a lower and a raise). Anything else is
  no tweaks.
  """
  @spec new(term()) :: t()
  def new(%{stats: %{}, ocean: %{}} = net),
    do: struct(__MODULE__, Map.take(net, [:stats, :ocean]))

  def new(list) when is_list(list), do: Enum.reduce(list, new(), &fold(&2, &1))
  def new(_other), do: new()

  @doc "`net` with the tap folded in; a malformed tap (or an old swap) changes nothing."
  @spec add(t(), term()) :: t()
  def add(net, tweak) do
    net = new(net)

    case valid?(tweak) and tweak do
      {:raise, stat} -> %{net | stats: bump(net.stats, stat, 1)}
      {:lower, stat} -> %{net | stats: bump(net.stats, stat, -1)}
      {:nudge, trait, :up} -> %{net | ocean: bump(net.ocean, trait, 1)}
      {:nudge, trait, :down} -> %{net | ocean: bump(net.ocean, trait, -1)}
      false -> net
    end
  end

  # Reading only: a pre-slice-6 list may hold swaps.
  defp fold(net, {:swap, from, to}) when from in @stats and to in @stats and from != to,
    do: net |> add({:lower, from}) |> add({:raise, to})

  defp fold(net, tweak), do: add(net, tweak)

  @doc "`net` without one `tweak`: the tap that takes it back."
  @spec undo(t(), Adjustments.tweak()) :: t()
  def undo(net, {:raise, stat}), do: add(net, {:lower, stat})
  def undo(net, {:lower, stat}), do: add(net, {:raise, stat})
  def undo(net, {:nudge, trait, :up}), do: add(net, {:nudge, trait, :down})
  def undo(net, {:nudge, trait, :down}), do: add(net, {:nudge, trait, :up})
  def undo(net, _other), do: new(net)

  @doc "How many entries `net` has."
  @spec size(t()) :: non_neg_integer()
  def size(%{stats: stats, ocean: ocean}), do: map_size(stats) + map_size(ocean)

  defp bump(map, key, by) do
    case Map.get(map, key, 0) + by do
      0 -> Map.delete(map, key)
      n -> Map.put(map, key, n)
    end
  end
end
