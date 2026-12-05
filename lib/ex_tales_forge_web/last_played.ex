defmodule TalesForgeWeb.LastPlayed do
  @moduledoc """
  When a tale was last played, for the home page: minutes or hours ago under a
  day, then "Yesterday" (the previous Europe/Stockholm calendar day), then the
  date (`3 Dec`, with the year when it is not the current one).
  """

  alias TalesForgeWeb.TimeAgo

  @doc """
  The words for `then`, seen at `now`.

  ## Examples

      iex> now = ~U[2026-12-05 10:41:00Z]
      iex> TalesForgeWeb.LastPlayed.words(~U[2026-12-05 10:40:30Z], now)
      "just now"
      iex> TalesForgeWeb.LastPlayed.words(~U[2026-12-05 10:23:00Z], now)
      "18 minutes ago"
      iex> TalesForgeWeb.LastPlayed.words(~U[2026-12-05 09:40:00Z], now)
      "1 hour ago"
      iex> TalesForgeWeb.LastPlayed.words(~U[2026-12-05 08:41:00Z], now)
      "2 hours ago"
      iex> TalesForgeWeb.LastPlayed.words(~U[2026-12-04 08:00:00Z], now)
      "Yesterday"
      iex> TalesForgeWeb.LastPlayed.words(~U[2026-11-30 08:00:00Z], ~U[2026-12-01 10:41:00Z])
      "Yesterday"
      iex> TalesForgeWeb.LastPlayed.words(~U[2026-12-03 08:00:00Z], now)
      "3 Dec"
      iex> TalesForgeWeb.LastPlayed.words(~U[2025-12-03 08:00:00Z], now)
      "3 Dec 2025"
  """
  @spec words(DateTime.t(), DateTime.t()) :: String.t()
  def words(%DateTime{} = then, %DateTime{} = now) do
    now |> DateTime.diff(then, :second) |> max(0) |> since(then, now)
  end

  defp since(s, _then, _now) when s < 60, do: "just now"
  defp since(s, _then, _now) when s < 3_600, do: ago(div(s, 60), "minute")
  defp since(s, _then, _now) when s < 86_400, do: ago(div(s, 3_600), "hour")
  defp since(_s, then, now), do: day(date(then), date(now), then)

  defp ago(1, unit), do: "1 #{unit} ago"
  defp ago(n, unit), do: "#{n} #{unit}s ago"

  defp day(then, now, dt) do
    cond do
      Date.diff(now, then) == 1 -> "Yesterday"
      then.year == now.year -> TimeAgo.stockholm(dt, "%-d %b")
      true -> TimeAgo.stockholm(dt, "%-d %b %Y")
    end
  end

  defp date(dt), do: dt |> TimeAgo.stockholm("%Y-%m-%d") |> Date.from_iso8601!()
end
