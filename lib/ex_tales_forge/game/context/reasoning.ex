defmodule TalesForge.Game.Context.Reasoning do
  @moduledoc """
  The GM cue for how deep the player character thinks when it inspects or
  picks up a clue, a notable item or an odd detail, from its INT (3 to 18, #1173, decision 0104). The
  cue asks questions and never solves the mystery. It is static for a game,
  so it stays in the fixed prompt prefix.

      iex> TalesForge.Game.Context.Reasoning.cue(10) =~ "raw physical facts"
      true
      iex> TalesForge.Game.Context.Reasoning.cue(16) =~ "who benefits"
      true
  """

  @look "When the character inspects or picks up a clue, a notable item or an odd detail, "
  @odd "add one short inner observation about what looks odd or deliberate"
  @why "one short inner \"why\" question about what the physical facts imply"

  @doc "The reasoning cue for the INT score `int` (10 when it has none)."
  @spec cue(term()) :: String.t()
  def cue(int), do: "
## Reasoning (INT)
" <> @look <> band(if(is_integer(int), do: int, else: 10))

  defp band(int) when int <= 11, do: "give the raw physical facts only. Give no deduction."
  defp band(int) when int <= 13, do: @odd <> "."

  defp band(int) when int <= 15,
    do:
      @odd <>
        ", and " <>
        @why <> " (for example: why were the missing parts kept freshly oiled, not destroyed?)."

  defp band(_int),
    do:
      @odd <>
        ", " <>
        @why <>
        ", and one sharp open question about motive or who benefits. " <>
        "Never name a suspect and never solve the mystery for the player."
end
