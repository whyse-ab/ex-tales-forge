defmodule TalesForge.CharacterCreation.Parts.Part do
  @moduledoc """
  One part of the character being created (`TalesForge.CharacterCreation.Parts`):
  its value, who set it (`:player`, `:gm` or `:tweak`), the player's own words
  when the player set it, and the player's line it came from.
  """

  @enforce_keys [:value, :set_by]
  defstruct value: nil, set_by: :gm, words: nil, turn: 0

  @type t :: %__MODULE__{
          value: String.t() | atom(),
          set_by: :player | :gm | :tweak,
          words: String.t() | nil,
          turn: non_neg_integer()
        }

  @doc """
  The part `stored` stands for: a part saved as a plain map (before parts were
  structs) becomes a struct.
  """
  @spec from(t() | map()) :: t()
  def from(%__MODULE__{} = part), do: part

  def from(%{} = stored),
    do: struct!(__MODULE__, Map.take(stored, [:value, :set_by, :words, :turn]))
end
