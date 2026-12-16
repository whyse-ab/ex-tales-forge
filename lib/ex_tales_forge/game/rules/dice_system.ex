defmodule TalesForge.Game.Rules.DiceSystem do
  @moduledoc """
  The dice system of a game.

  There is one system: `"skill_d20"`, a roll-under system. A skill check
  succeeds when 1d20 is equal to or less than the effective skill
  (`TalesForge.Game.Rules.Mechanics.resolve_check/3`).

  A session's `world_state["game_system"]` names its system. New sessions get
  the default (`"skill_d20"`).

      iex> TalesForge.Game.Rules.DiceSystem.default()
      "skill_d20"
      iex> TalesForge.Game.Rules.DiceSystem.for_world(%{})
      "skill_d20"
      iex> TalesForge.Game.Rules.DiceSystem.for_world(%{"game_system" => "skill_d20"})
      "skill_d20"
  """

  @default "skill_d20"
  @systems [@default]

  @doc "The default dice system."
  @spec default() :: String.t()
  def default, do: @default

  @doc "The known dice systems."
  @spec systems() :: [String.t()]
  def systems, do: @systems

  @doc "The dice system of a world state: its `game_system`, or the default."
  @spec for_world(map() | nil) :: String.t()
  def for_world(%{"game_system" => system}) when is_binary(system) and system != "", do: system
  def for_world(_world), do: @default

  @doc "The sides of the die of the dice system."
  @spec die() :: pos_integer()
  def die, do: 20
end
