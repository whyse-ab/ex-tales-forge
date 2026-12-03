defmodule TalesForge.ConfigFlagsTest do
  @moduledoc """
  The seven hobby-mode flags default to on when their env var is unset.
  `TalesForge.Config.on?/1` is unchanged (other flags still default off).
  """
  use ExUnit.Case, async: false

  alias TalesForge.Config

  @keys ~w(INN_WORLD WORLD_ANTAGONIST COMBAT_OPPOSED TURN_PREMISE_FIRST
           LOCATION_GRID CHARACTER_MEMORY NPC_REACTIONS)

  setup do
    previous = for key <- @keys, into: %{}, do: {key, System.get_env(key)}

    on_exit(fn ->
      for {key, value} <- previous do
        if value, do: System.put_env(key, value), else: System.delete_env(key)
      end
    end)

    :ok
  end

  defp unset(name), do: System.delete_env(name)

  test "INN_WORLD defaults to on" do
    unset("INN_WORLD")
    assert Config.inn_world?()
    System.put_env("INN_WORLD", "off")
    refute Config.inn_world?()
  end

  test "WORLD_ANTAGONIST defaults to on" do
    unset("WORLD_ANTAGONIST")
    assert Config.world_antagonist?()
    System.put_env("WORLD_ANTAGONIST", "off")
    refute Config.world_antagonist?()
  end

  test "COMBAT_OPPOSED defaults to on" do
    unset("COMBAT_OPPOSED")
    assert Config.combat_opposed?()
    System.put_env("COMBAT_OPPOSED", "off")
    refute Config.combat_opposed?()
  end

  test "TURN_PREMISE_FIRST defaults to on" do
    unset("TURN_PREMISE_FIRST")
    assert Config.turn_premise_first?()
    System.put_env("TURN_PREMISE_FIRST", "off")
    refute Config.turn_premise_first?()
  end

  test "LOCATION_GRID defaults to on" do
    unset("LOCATION_GRID")
    assert Config.location_grid?()
    System.put_env("LOCATION_GRID", "off")
    refute Config.location_grid?()
  end

  test "CHARACTER_MEMORY defaults to on" do
    unset("CHARACTER_MEMORY")
    assert Config.character_memory() == :on
    System.put_env("CHARACTER_MEMORY", "shadow")
    assert Config.character_memory() == :shadow
    System.put_env("CHARACTER_MEMORY", "off")
    assert Config.character_memory() == :off
  end

  test "other flags still default off via on?/1" do
    unset("NPC_REACTIONS")
    refute Config.npc_reactions?()
  end
end
