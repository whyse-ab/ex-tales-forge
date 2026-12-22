defmodule TalesForge.Game.Labels do
  @moduledoc """
  Shared plain-English label helpers for internal snake_case keys.
  """

  @doc """
  Turns an internal snake_case key into a plain-English label.

      iex> TalesForge.Game.Labels.humanize("guild_steward")
      "Guild steward"
      iex> TalesForge.Game.Labels.humanize("innkeep")
      "Innkeep"
      iex> TalesForge.Game.Labels.humanize(nil)
      nil
  """
  @spec humanize(String.t() | atom() | nil) :: String.t() | nil
  def humanize(nil), do: nil

  def humanize(value) do
    case value |> to_string() |> String.trim() do
      "" -> nil
      text -> text |> String.replace("_", " ") |> String.capitalize()
    end
  end
end
