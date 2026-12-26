defmodule TalesForge.Game.Chronicle.Offers.Open do
  @moduledoc """
  Finds the open offer fact to a listener (issue #1286).
  """

  alias TalesForge.Game.Chronicle.Facts

  @spec find([Facts.row()], String.t()) :: map() | nil
  def find(rows, listener) do
    rows
    |> Enum.with_index()
    |> Enum.filter(fn {row, _index} -> to_listener?(row, listener) end)
    |> List.last()
    |> still_open(rows, listener)
  end

  defp to_listener?(%{kind: "chronicle.fact", payload: %{"fact" => "offer"} = offer}, listener) do
    offer?(offer) and addressed?(offer, listener) and not own_place_offer?(offer, listener)
  end

  defp to_listener?(_row, _listener), do: false

  defp offer?(%{"status" => "proposed"}), do: true
  defp offer?(%{"open" => false}), do: true
  defp offer?(_old_offer), do: false

  defp addressed?(offer, listener), do: offer["to"] == listener or is_nil(offer["to"])

  defp own_place_offer?(offer, listener),
    do: offer["proposed_by"] == listener and is_nil(offer["to"])

  defp still_open(nil, _rows, _listener), do: nil
  defp still_open({%{payload: %{"open" => false}}, _index}, _rows, _listener), do: nil

  defp still_open({%{payload: offer}, index}, rows, listener) do
    seller = offer["proposed_by"]

    if together?(rows, seller, listener) and not parted?(rows, index, [seller, listener]),
      do: offer
  end

  defp together?(rows, seller, listener),
    do: Facts.place(rows, seller) == Facts.place(rows, listener)

  defp parted?(rows, index, parties) do
    rows
    |> Enum.drop(index + 1)
    |> Enum.any?(&moved?(&1, parties))
  end

  defp moved?(%{kind: "chronicle.fact", payload: %{"fact" => "move", "who" => who}}, parties),
    do: who in parties

  defp moved?(_row, _parties), do: false
end
