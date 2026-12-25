defmodule TalesForge.Characters.Premade do
  @moduledoc """
  The adventure's pre-made player character, offered as "Play as <name>" on
  the creation page (#1268).
  """

  alias TalesForge.World

  @spec fetch(String.t()) :: map() | nil
  def fetch(adventure_id) when is_binary(adventure_id) do
    case World.pack(adventure_id, []) do
      %{player_character: %{"name" => name} = character} when is_binary(name) and name != "" ->
        character

      _none ->
        nil
    end
  rescue
    ArgumentError -> nil
  end

  @spec prompt_line(String.t()) :: String.t()
  def prompt_line(adventure_id) do
    case fetch(adventure_id) do
      %{"name" => name} ->
        "The pre-made player character of this adventure is #{name}. The player may play as #{name} or use that name. #{name} is a player character of this adventure."

      nil ->
        ""
    end
  end
end
