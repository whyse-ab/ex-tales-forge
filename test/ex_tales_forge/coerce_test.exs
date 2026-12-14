defmodule TalesForge.CoerceTest do
  use ExUnit.Case, async: true

  alias TalesForge.Game.Rules.Coerce

  doctest TalesForge.Game.Rules.Coerce

  test "to_int/2 falls back for nil, strings and other terms" do
    assert Coerce.to_int(nil, 5) == 5
    assert Coerce.to_int("12", 5) == 5
    assert Coerce.to_int(%{}, 0) == 0
    assert Coerce.to_int(-2.7, 0) == -2
  end

  test "to_int/2 raises on a fractional Decimal, as the old SQL-sum helpers did" do
    assert_raise ArgumentError, fn -> Coerce.to_int(Decimal.new("1.5"), 0) end
  end

  test "parse_int/2 reads a leading integer and falls back otherwise" do
    assert Coerce.parse_int("-4", 0) == -4
    assert Coerce.parse_int("", 9) == 9
    assert Coerce.parse_int(nil, 9) == 9
    assert Coerce.parse_int(Decimal.new(3), 0) == 3
  end
end
