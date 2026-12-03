defmodule TalesForge.FlagEnv do
  @moduledoc """
  Pins the hobby-mode flags off for tests written against the old default.
  The flags default to on; tests that assume the off path call pin_off! from setup.
  """

  @flags ~w(INN_WORLD WORLD_ANTAGONIST COMBAT_OPPOSED TURN_PREMISE_FIRST
            LOCATION_GRID CHARACTER_MEMORY)

  @doc "ExUnit setup: set the hobby-mode flags to off, and restore them after the test."
  @spec pin_off!(map()) :: :ok
  def pin_off!(_context \\ %{}) do
    previous = Map.new(@flags, &{&1, System.get_env(&1)})

    ExUnit.Callbacks.on_exit(fn ->
      Enum.each(previous, fn
        {key, nil} -> System.delete_env(key)
        {key, value} -> System.put_env(key, value)
      end)
    end)

    Enum.each(@flags, &System.put_env(&1, "off"))
    :ok
  end
end
