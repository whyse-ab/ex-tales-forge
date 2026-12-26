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

  @spec open_offer([Facts.row()], String.t()) :: {:ok, t()} | {:refused, String.t()}
  def open_offer(rows, actor) do
    case open(rows, actor) do
      nil -> {:refused, "no offer is open"}
      offer -> {:ok, offer}
    end
  end

  @spec close_offer(t()) :: map()
  def close_offer(offer), do: %{"fact" => "offer", "to" => offer.to, "open" => false}
end
