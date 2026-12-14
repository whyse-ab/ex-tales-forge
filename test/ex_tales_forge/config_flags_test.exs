defmodule TalesForge.ConfigFlagsTest do
  @moduledoc """
  `TalesForge.Ops.Config.on?/1`: a flag whose env var is unset is off.
  """
  use ExUnit.Case, async: false

  alias TalesForge.Ops.Config

  setup do
    previous = System.get_env("NPC_REACTIONS")

    on_exit(fn ->
      if previous,
        do: System.put_env("NPC_REACTIONS", previous),
        else: System.delete_env("NPC_REACTIONS")
    end)

    :ok
  end

  test "a flag that is not set is off, and 'on' turns it on" do
    System.delete_env("NPC_REACTIONS")
    refute Config.npc_reactions?()
    System.put_env("NPC_REACTIONS", "on")
    assert Config.npc_reactions?()
  end
end
