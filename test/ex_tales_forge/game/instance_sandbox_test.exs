defmodule TalesForge.Game.InstanceSandboxTest do
  # Issue 1196: an instance started by an async test works on the test's
  # behalf (`$callers`), so it reads the database in :manual sandbox mode.
  use TalesForge.DataCase, async: true

  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions

  test "the instance loads and answers under async: true" do
    {:ok, session} = Sessions.create_session(%{name: "Sandbox"})
    supervisor = Process.whereis(TalesForge.World.Supervisor)

    assert is_list(Instance.chronicle(session.id, :chronicle))

    pid = Instance.whereis(session.id)
    {:dictionary, dict} = Process.info(pid, :dictionary)
    assert self() in dict[:"$callers"]
    assert Process.alive?(pid)
    assert Process.whereis(TalesForge.World.Supervisor) == supervisor
  end
end
