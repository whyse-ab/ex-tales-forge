defmodule TalesForge.CharacterCreation.Tap.Many do
  @moduledoc """
  A drag, Home or End on a slider: the same tap as `TalesForge.CharacterCreation.Tap.add/2`
  made up to `n` times, stopping at the first one that does not hold.
  """

  alias TalesForge.CharacterCreation.{Adjustments, Draft, Tap}

  @doc "The draft with `tweak` added up to `n` times, or `:error` when not even once holds."
  @spec add(Draft.t(), Adjustments.tweak(), pos_integer()) :: {:ok, Draft.t()} | :error
  def add(draft, tweak, n) do
    Enum.reduce_while(1..n//1, :error, fn _step, acc ->
      case Tap.add(from(acc, draft), tweak) do
        {:ok, next} -> {:cont, {:ok, next}}
        :error -> {:halt, acc}
      end
    end)
  end

  defp from({:ok, draft}, _start), do: draft
  defp from(:error, start), do: start
end
