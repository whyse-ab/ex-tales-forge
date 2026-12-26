defmodule TalesForge.Game.Chronicle.Offers do
  @moduledoc """
  The open offer of the chronicle (#915). Reads offer facts with trust pricing.
  """

  alias TalesForge.Game.Chronicle.Facts

  @typedoc "An open offer: a `:proposed` exchange. See `Offers.Proposed`."
  @type t :: TalesForge.Game.Chronicle.Offers.Proposed.t()

  @spec open([Facts.row()], String.t()) :: t() | nil
  defdelegate open(rows, listener), to: __MODULE__.Proposed

  @spec proposed(
          [Facts.row()],
          {String.t(), String.t() | nil, String.t(), pos_integer(), integer()}
        ) :: map()
  defdelegate proposed(rows, terms), to: __MODULE__.Proposed
end
