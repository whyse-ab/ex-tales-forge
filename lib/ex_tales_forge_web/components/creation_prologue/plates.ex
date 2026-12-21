defmodule TalesForgeWeb.CreationPrologue.Plates do
  @moduledoc """
  Chapter-plate selection helper for `TalesForgeWeb.CreationPrologue`
  (decision 0094).
  """

  @doc "The beat number of the plate active on beat 1, or `nil`."
  @spec initial_beat([%{beat: pos_integer()}]) :: pos_integer() | nil
  def initial_beat(plates) do
    plates
    |> Enum.filter(&(&1.beat <= 1))
    |> List.last()
    |> case do
      %{beat: beat} -> beat
      nil -> nil
    end
  end
end
