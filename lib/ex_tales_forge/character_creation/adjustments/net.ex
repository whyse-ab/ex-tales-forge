defmodule TalesForge.CharacterCreation.Adjustments.Net do
  @moduledoc """
  The net store of `TalesForge.CharacterCreation.Adjustments`: a delta per
  stat and an offset per trait, with no zero entries, so taps that cancel
  leave nothing and the store has at most six plus five entries.
  """

  alias TalesForge.CharacterCreation.Adjustments

  defstruct stats: %{}, ocean: %{}

  @typedoc "The net tweaks: stat deltas (summing to zero) and trait offsets, no zero entries."
  @type t :: %__MODULE__{stats: %{String.t() => integer()}, ocean: %{String.t() => integer()}}

  @stats ~w(STR DEX CON INT WIS CHA)
  @traits ~w(openness conscientiousness extraversion agreeableness neuroticism)

  @doc "The six stats, in sheet order."
  @spec stats() :: [String.t()]
  def stats, do: @stats

  @doc "The five OCEAN traits, in sheet order."
  @spec traits() :: [String.t()]
  def traits, do: @traits

  @doc "True for a well-formed tap (known stats or trait, a real move)."
  @spec valid?(term()) :: boolean()
  def valid?({:swap, from, to}), do: from in @stats and to in @stats and from != to
  def valid?({:nudge, trait, dir}), do: trait in @traits and dir in [:up, :down]
  def valid?(_other), do: false

  @doc "No tweaks."
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc """
  The net tweaks in `term`: already net (the struct, or the plain map a draft
  saved in slice 6 holds), or the ordered list a draft saved before that
  (each entry folded in with `add/2`). Anything else is no tweaks.
  """
  @spec new(term()) :: t()
  def new(%{stats: %{}, ocean: %{}} = net),
    do: struct(__MODULE__, Map.take(net, [:stats, :ocean]))

  def new(list) when is_list(list), do: Enum.reduce(list, new(), &add(&2, &1))
  def new(_other), do: new()

  @doc "`net` with the tap folded in; a malformed tap changes nothing."
  @spec add(t(), term()) :: t()
  def add(net, tweak) do
    net = new(net)

    case valid?(tweak) and tweak do
      {:swap, from, to} -> %{net | stats: net.stats |> bump(from, -1) |> bump(to, 1)}
      {:nudge, trait, :up} -> %{net | ocean: bump(net.ocean, trait, 1)}
      {:nudge, trait, :down} -> %{net | ocean: bump(net.ocean, trait, -1)}
      false -> net
    end
  end

  @doc "`net` without one `tweak`: the tap that takes it back."
  @spec undo(t(), Adjustments.tweak()) :: t()
  def undo(net, {:swap, from, to}), do: add(net, {:swap, to, from})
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
