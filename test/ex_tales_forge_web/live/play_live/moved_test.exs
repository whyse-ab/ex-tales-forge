defmodule TalesForgeWeb.PlayLive.MovedTest do
  # Issue #1201: a pickup that earns memories shows them in What you remember at once.
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.Game
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Sessions
  alias TalesForgeWeb.PlayLive.Moved

  test "reload/2 after /pick up (no move fact) puts the new item memories in :memories" do
    s = new(:tin_valley)
    s = seed(s, [%{"fact" => "at", "thing" => s.actor, "place" => "old_adit"}])

    socket = %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, session: Sessions.get_session!(s.session), memories: []}
    }

    said = Talk.player(s.session, s.actor, "/pick up water-gate pin")
    refute Enum.any?(said.facts, &match?(%{payload: %{"fact" => "move"}}, &1))
    assert Enum.any?(said.facts, &match?(%{payload: %{"fact" => "memory"}}, &1))

    memories = Moved.reload(socket, said).assigns.memories
    assert memories != []
    assert memories == Game.memories(s.session)
    assert inspect(memories) =~ "water-gate pin"
  end
end
