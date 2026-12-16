defmodule TalesForge.ConfigFlagsTest do
  @moduledoc """
  `TalesForge.Ops.Config.on?/1`: a flag whose env var is unset is off.
  """
  use ExUnit.Case, async: false

  alias TalesForge.Ops.Config

  setup do
    previous = System.get_env("SKILL_SPLIT")

    on_exit(fn ->
      if previous,
        do: System.put_env("SKILL_SPLIT", previous),
        else: System.delete_env("SKILL_SPLIT")
    end)

    :ok
  end

  test "a flag that is not set is off, and 'on' turns it on" do
    System.delete_env("SKILL_SPLIT")
    refute Config.skill_split?()
    System.put_env("SKILL_SPLIT", "on")
    assert Config.skill_split?()
  end
end
