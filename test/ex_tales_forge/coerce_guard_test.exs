defmodule TalesForge.CoerceGuardTest do
  @moduledoc """
  `TalesForge.Game.Rules.Coerce` is the only `to_int` in `lib/`. Six private copies
  with drifting rules (some parsed strings, some did not, two read
  `Decimal`) were merged into it; this keeps a seventh from growing back.
  """
  use ExUnit.Case, async: true

  @home "lib/ex_tales_forge/game/rules/coerce.ex"
  @copy ~r/^\s*defp?\s+to_int\(/m

  test "no to_int helper outside TalesForge.Game.Rules.Coerce" do
    {out, 0} = System.cmd("git", ["ls-files", "lib/*.ex"])

    copies =
      for file <- String.split(out, "\n", trim: true),
          file != @home,
          File.regular?(file),
          Regex.match?(@copy, File.read!(file)),
          do: file

    assert copies == [], """
    These files define their own to_int:

    #{Enum.join(copies, "\n")}

    Use TalesForge.Game.Rules.Coerce.to_int/2 (numbers, Decimal) or
    TalesForge.Game.Rules.Coerce.parse_int/2 (also parses strings) instead.
    """
  end
end
