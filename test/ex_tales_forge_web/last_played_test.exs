defmodule TalesForgeWeb.LastPlayedTest do
  use ExUnit.Case, async: true

  doctest TalesForgeWeb.LastPlayed

  test "the date is the Stockholm day: 23:30 UTC on 4 Dec is already 5 Dec in Stockholm" do
    now = ~U[2026-12-06 10:00:00Z]
    assert TalesForgeWeb.LastPlayed.words(~U[2026-12-04 23:30:00Z], now) == "Yesterday"
    assert TalesForgeWeb.LastPlayed.words(~U[2026-12-04 22:30:00Z], now) == "4 Dec"
  end

  test "a time after now (clock skew) reads as just now" do
    assert TalesForgeWeb.LastPlayed.words(~U[2026-12-05 12:00:30Z], ~U[2026-12-05 12:00:00Z]) ==
             "just now"
  end
end
