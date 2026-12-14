defmodule TalesForge.Game.Rules.Coerce do
  @moduledoc """
  Turns a loosely typed value into an integer with a fallback: character
  stats and skills read from JSON maps, and SQL sums that come back as
  `Decimal`. The one home for this; a `to_int` helper anywhere else fails
  `TalesForge.CoerceGuardTest`.

  `to_int/2` takes numbers only and `parse_int/2` also reads a string such
  as `"12"`. Pick the one whose answer for a string you want.
  """

  @doc """
  Returns `value` as an integer: an integer as is, a float truncated toward
  zero, an integral `Decimal` converted (a fractional one raises
  `ArgumentError`). Anything else, a string included, returns `default`.

      iex> TalesForge.Game.Rules.Coerce.to_int(7.9, 0)
      7
      iex> TalesForge.Game.Rules.Coerce.to_int("7", 0)
      0
      iex> TalesForge.Game.Rules.Coerce.to_int(Decimal.new(12), 0)
      12
  """
  @spec to_int(term(), integer()) :: integer()
  def to_int(value, _default) when is_integer(value), do: value
  def to_int(value, _default) when is_float(value), do: trunc(value)
  def to_int(%Decimal{} = value, _default), do: Decimal.to_integer(value)
  def to_int(_value, default), do: default

  @doc """
  Like `to_int/2`, but a string is parsed by `Integer.parse/1` (a leading
  integer counts, so `"12 points"` is 12); a string without one returns
  `default`.

      iex> TalesForge.Game.Rules.Coerce.parse_int("12 points", 0)
      12
      iex> TalesForge.Game.Rules.Coerce.parse_int("many", 10)
      10
      iex> TalesForge.Game.Rules.Coerce.parse_int(3.5, 10)
      3
  """
  @spec parse_int(term(), integer()) :: integer()
  def parse_int(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {int, _rest} -> int
      :error -> default
    end
  end

  def parse_int(value, default), do: to_int(value, default)
end
