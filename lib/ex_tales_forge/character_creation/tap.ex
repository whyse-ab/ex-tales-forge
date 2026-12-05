defmodule TalesForge.CharacterCreation.Tap do
  @moduledoc """
  One tap on the creation page's sheet, on a draft
  (`TalesForge.CharacterCreation.Adjustments`, `TalesForge.CharacterCreation.Tweaked`):

  * `add/2` folds the tap into the net tweaks when it holds now (it parks
    nothing new and something is derived); `add/3` does so up to `n` times
    (a drag, Home or End), stopping at the first tap that does not hold;
  * `discard/2` lets one parked step go, and only one that is parked on that draft.

  Both are pure, so `TalesForgeWeb.CreationLive.Tweaks` can make the same tap
  again on a newer row (`TalesForgeWeb.CreationLive.Save`).
  """

  alias TalesForge.CharacterCreation.{Adjustments, Draft, Tweaked}

  @dirs %{"up" => :up, "down" => :down}

  @doc "The draft with `tweak` added, or `:error` when it does not hold now."
  @spec add(Draft.t(), Adjustments.tweak()) :: {:ok, Draft.t()} | :error
  def add(draft, tweak) do
    {_draft, _sheet, before} = Tweaked.settle(draft)
    tweaked = %{draft | adjustments: Adjustments.add(draft.adjustments, tweak)}

    case Adjustments.valid?(tweak) && Tweaked.settle(tweaked) do
      {tweaked, %{}, parked} when length(parked) <= length(before) -> {:ok, tweaked}
      _ -> :error
    end
  end

  @doc "The draft without one parked `tweak` (parked on this draft now), or `:error`."
  @spec discard(Draft.t(), Adjustments.tweak() | nil) :: {:ok, Draft.t()} | :error
  def discard(draft, tweak) do
    {_draft, _sheet, parked} = Tweaked.settle(draft)

    if List.keymember?(parked, tweak, 0),
      do: {:ok, %{draft | adjustments: Adjustments.undo(draft.adjustments, tweak)}},
      else: :error
  end

  @doc "The draft with `tweak` added up to `n` times, or `:error` when not even once holds."
  @spec add(Draft.t(), Adjustments.tweak(), pos_integer()) :: {:ok, Draft.t()} | :error
  def add(draft, tweak, n) do
    Enum.reduce_while(1..n//1, :error, fn _step, acc ->
      case add(acc_draft(acc, draft), tweak) do
        {:ok, next} -> {:cont, {:ok, next}}
        :error -> {:halt, acc}
      end
    end)
  end

  defp acc_draft({:ok, draft}, _start), do: draft
  defp acc_draft(:error, start), do: start

  @doc "The tap a Discard button names (`kind`, `a`, `b`), or `nil`."
  @spec from_params(map()) :: Adjustments.tweak() | nil
  def from_params(%{"kind" => "raise", "a" => stat}), do: {:raise, stat}
  def from_params(%{"kind" => "lower", "a" => stat}), do: {:lower, stat}
  def from_params(%{"kind" => "nudge", "a" => trait, "b" => dir}), do: {:nudge, trait, @dirs[dir]}
  def from_params(_params), do: nil
end
