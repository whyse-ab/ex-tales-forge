defmodule TalesForge.World.ClockTest do
  use ExUnit.Case, async: true

  alias TalesForge.World.Clock

  test "tick constants match 15-minute tranches" do
    assert Clock.minutes_per_tick() == 15
    assert Clock.ticks_per_hour() == 4
    assert Clock.ticks_per_day() == 96
  end

  test "format/1 includes day and late afternoon for default start tick" do
    tick = Clock.default_start_tick()
    assert Clock.format(tick) =~ "Day 1"
    assert Clock.format(tick) =~ "late afternoon"
  end

  test "advance/2 increments tick and refreshes world_clock label" do
    world = %{"world_tick" => 36, "world_clock" => "old"}

    advanced = Clock.advance(world, 4)

    assert advanced["world_tick"] == 40
    assert advanced["world_clock"] == Clock.format(40)
  end

  test "parse_duration/1 reads numbered stays and defaults to one hour" do
    assert Clock.parse_duration("I wait") == 4
    assert Clock.parse_duration("I rest") == 4
    assert Clock.parse_duration("sleep") == 32
    assert Clock.parse_duration("wait 2 hours") == 8
    assert Clock.parse_duration("I spend three days drinking and gambling") == 288
    assert Clock.parse_duration("stay a week") == Clock.max_wait_ticks()
    assert Clock.parse_duration("wait 30 days") == Clock.max_wait_ticks()
  end

  test "clamp_wait/1 coerces string and float ticks" do
    assert Clock.clamp_wait("288") == 288
    assert Clock.clamp_wait(288.0) == 288
    assert Clock.clamp_wait(288) == 288
  end
end
