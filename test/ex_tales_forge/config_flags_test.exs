defmodule TalesForge.ConfigFlagsTest do
  @moduledoc """
  `TalesForge.Ops.Config.on?/1`: a flag whose env var is unset is off.
  """
  use ExUnit.Case, async: false

  alias TalesForge.Ops.Config

  setup do
    previous = System.get_env("SKILL_DETAIL_LEVEL")

    on_exit(fn ->
      if previous,
        do: System.put_env("SKILL_DETAIL_LEVEL", previous),
        else: System.delete_env("SKILL_DETAIL_LEVEL")
    end)

    :ok
  end

  test "a flag that is not set is off, and 'on' turns it on" do
    System.delete_env("SKILL_DETAIL_LEVEL")
    refute Config.skill_detail_level?()
    System.put_env("SKILL_DETAIL_LEVEL", "on")
    assert Config.skill_detail_level?()
  end
end
