defmodule TalesForge.Characters.Charisma do
  @moduledoc """
  Charisma (CHA) bands, first-impression trust, trust drift scaling, and cues.
  """

  @type band :: :low | :average | :high

  @doc """
      iex> TalesForge.Characters.Charisma.band(8)
      :low
      iex> TalesForge.Characters.Charisma.band(9)
      :average
      iex> TalesForge.Characters.Charisma.band(13)
      :average
      iex> TalesForge.Characters.Charisma.band(14)
      :high
      iex> TalesForge.Characters.Charisma.band(nil)
      :average
  """
  @spec band(term()) :: band()
  def band(cha) when is_integer(cha) and cha <= 8, do: :low
  def band(cha) when is_integer(cha) and cha >= 14, do: :high
  def band(_cha), do: :average

  @doc """
      iex> TalesForge.Characters.Charisma.starting_trust(7)
      -0.25
      iex> TalesForge.Characters.Charisma.starting_trust(11)
      0.0
      iex> TalesForge.Characters.Charisma.starting_trust(16)
      0.25
  """
  @spec starting_trust(term()) :: float()
  def starting_trust(cha) do
    case band(cha) do
      :low -> -0.25
      :average -> 0.0
      :high -> 0.25
    end
  end

  @doc """
      iex> TalesForge.Characters.Charisma.scale_delta(-0.20, 7)
      -0.25
      iex> TalesForge.Characters.Charisma.scale_delta(0.05, 7)
      0.0375
      iex> TalesForge.Characters.Charisma.scale_delta(-0.20, 11)
      -0.2
      iex> TalesForge.Characters.Charisma.scale_delta(-0.20, 16)
      -0.15
      iex> TalesForge.Characters.Charisma.scale_delta(0.05, 16)
      0.0625
      iex> TalesForge.Characters.Charisma.scale_delta(0.0, 7)
      0.0
  """
  @spec scale_delta(number(), term()) :: float()
  def scale_delta(delta, _cha) when is_number(delta) and delta == 0, do: 0.0

  def scale_delta(delta, cha) when is_number(delta) do
    factor = factor(band(cha), delta < 0)
    Float.round(delta * factor * 1.0, 4)
  end

  @doc """
      iex> TalesForge.Characters.Charisma.cue(7) =~ "cool and guarded"
      true
      iex> TalesForge.Characters.Charisma.cue(11) =~ "neutral"
      true
      iex> TalesForge.Characters.Charisma.cue(16) =~ "warm and receptive"
      true
  """
  @spec cue(term()) :: String.t()
  def cue(cha) do
    case band(cha) do
      :low ->
        "First impression: they come across as blunt and awkward; meet them cool and guarded until they earn trust."

      :average ->
        "First impression: they come across as plain and ordinary; meet them neutral."

      :high ->
        "First impression: they come across as poised and winning; meet them warm and receptive."
    end
  end

  @spec cue_line(term()) :: String.t() | nil
  def cue_line(cha) when is_integer(cha), do: cue(cha)
  def cue_line(_cha), do: nil

  defp factor(:low, true), do: 1.25
  defp factor(:low, false), do: 0.75
  defp factor(:high, true), do: 0.75
  defp factor(:high, false), do: 1.25
  defp factor(:average, _negative?), do: 1.0
end
