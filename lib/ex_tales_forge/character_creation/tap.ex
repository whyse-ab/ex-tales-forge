defmodule TalesForge.CharacterCreation.Tap do
  @moduledoc """
  One tap on the creation page's sheet, on a draft
  (`TalesForge.CharacterCreation.Adjustments`, `TalesForge.CharacterCreation.Tweaked`):

  * `add/2` folds the tap into the net tweaks when it holds now (it parks
    nothing new and something is derived);
  * `discard/3` lets one parked step go, and only a parked one.

  Both are pure, so `TalesForgeWeb.CreationLive.Tweaks` can make the same tap
  again on a newer row (`TalesForgeWeb.CreationLive.Save`).
  """

  alias TalesForge.CharacterCreation.{Adjustments, Tweaked}

  @dirs %{"up" => :up, "down" => :down}

  @doc "The draft with `tweak` added, or `:error` when it does not hold now."
  @spec add(map(), Adjustments.tweak()) :: {:ok, map()} | :error
  def add(draft, tweak) do
    {_draft, _sheet, before} = Tweaked.settle(draft)
    tweaked = %{draft | adjustments: Adjustments.add(draft.adjustments, tweak)}

    case Adjustments.valid?(tweak) && Tweaked.settle(tweaked) do
      {tweaked, %{}, parked} when length(parked) <= length(before) -> {:ok, tweaked}
      _ -> :error
    end
  end

  @doc "The draft without one parked `tweak` (`parked` as the page shows it), or `:error`."
  @spec discard(map(), [Adjustments.parked()], Adjustments.tweak() | nil) :: {:ok, map()} | :error
  def discard(draft, parked, tweak) do
    if Enum.any?(parked, &match?({^tweak, _why}, &1)),
      do: {:ok, %{draft | adjustments: Adjustments.undo(draft.adjustments, tweak)}},
      else: :error
  end

  @doc "The tap a Discard button names (`kind`, `a`, `b`), or `nil`."
  @spec from_params(map()) :: Adjustments.tweak() | nil
  def from_params(%{"kind" => "swap", "a" => from, "b" => to}), do: {:swap, from, to}
  def from_params(%{"kind" => "nudge", "a" => trait, "b" => dir}), do: {:nudge, trait, @dirs[dir]}
  def from_params(_params), do: nil
end
