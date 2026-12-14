defmodule TalesForge.Turn.CoinLine do
  @moduledoc """
  The coin change of a turn as one line for the player view (#662, #833):
  the signed amount, said as the price line says it
  (`TalesForge.World.money/1`), and what it was for, for example
  "−3 silver (room)". A turn with no coin change has no line. Pure: the
  caller gives the outcome record.
  """

  @doc """
  The coin-change line of the outcome `record`, or nil.

      iex> TalesForge.Turn.CoinLine.text(%{"coins" => %{"delta_copper" => -30},
      ...>   "items" => %{"gained" => [%{"name" => "room"}], "lost" => []}})
      "−3 silver (room)"
      iex> TalesForge.Turn.CoinLine.text(%{"coins" => %{"delta_copper" => 0}})
      nil
  """
  @spec text(map() | nil) :: String.t() | nil
  def text(%{"coins" => %{"delta_copper" => delta}} = record)
      when is_integer(delta) and delta != 0 do
    sign = if delta < 0, do: "−", else: "+"
    line = sign <> TalesForge.World.money(abs(delta))

    case reason(record) do
      nil -> line
      reason -> "#{line} (#{reason})"
    end
  end

  def text(_record), do: nil

  # What the coins were for: the items gained, else the items lost.
  defp reason(record) do
    items = record["items"] || %{}

    [items["gained"], items["lost"]]
    |> Enum.map(&List.wrap/1)
    |> Enum.find(&(&1 != []))
    |> case do
      nil -> nil
      list -> Enum.map_join(list, ", ", &String.downcase(&1["name"] || &1["id"] || ""))
    end
  end

  @doc "The outcome record among the turn's `events`, or nil."
  @spec record([map()]) :: map() | nil
  def record(events) do
    Enum.find_value(events, fn
      %{"kind" => "turn.outcome", "payload" => record} -> record
      _event -> nil
    end)
  end
end
