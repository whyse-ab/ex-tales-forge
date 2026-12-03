defmodule TalesForge.ConfigFlagsTest do
  @moduledoc """
  The seven hobby-mode flags default to on when their env var is unset.
  `TalesForge.Config.on?/1` is unchanged (other flags still default off).
  """
  use ExUnit.Case, async: false

  alias TalesForge.Config

  @keys ~w(WORLD_ANTAGONIST
           NPC_REACTIONS)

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

  test "WORLD_ANTAGONIST defaults to on" do
    unset("WORLD_ANTAGONIST")
    assert Config.world_antagonist?()
    System.put_env("WORLD_ANTAGONIST", "off")
    refute Config.world_antagonist?()
  end

  test "other flags still default off via on?/1" do
    unset("NPC_REACTIONS")
    refute Config.npc_reactions?()
  end
end
