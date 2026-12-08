defmodule TalesForge.Game.JevWindowTest do
  use ExUnit.Case, async: true

  alias TalesForge.Game.JevWindow

  doctest JevWindow

  test "a player line is cut to 300 characters and a reply keeps its last 800" do
    long = String.duplicate("a", 400) <> String.duplicate("b", 900)

    [kept] =
      JevWindow.window([%{"player" => long, "reply" => long}], window: 1, window_tokens: 2000)

    assert String.length(kept["player"]) == 300
    assert kept["reply"] == String.slice(long, -800, 800)
  end

  test "an opening scene has no player line, and a missing reply is left out" do
    assert JevWindow.window([%{"player" => nil, "reply" => "Rain."}, %{"player" => "Hi"}],
             window: 2
           ) ==
             [%{"reply" => "Rain."}, %{"player" => "Hi"}]
  end

  test "nothing is sent for a missing list" do
    assert JevWindow.window(nil, window: 3) == []
  end
end
