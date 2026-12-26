defmodule TalesForge.Game.Chronicle.TalkStubTest do
  use ExUnit.Case, async: true

  alias TalesForge.Game.Chronicle.TalkStub

  test "concurrent processes each receive only their own stubbed replies and notifications" do
    parent = self()

    task_a =
      Task.async(fn ->
        TalkStub.put(
          pid: self(),
          reads: %{"greet" => %{verb: "/say", person: "brenna"}},
          lines: ["Line A1", "Line A2"],
          names: %{"intro" => "Brenna Holt"}
        )

        send(parent, {:ready, :a})
        assert_receive :go

        assert {:ok, %{verb: "/say", person: "brenna"}} =
                 TalkStub.read("greet", %{verbs: []}, session_id: "a")

        assert {:ok, "Line A1"} = TalkStub.speak("sys", "usr", session_id: "a")
        assert {:ok, "Line A2"} = TalkStub.speak("sys", "usr", session_id: "a")
        assert {:ok, "Line A2"} = TalkStub.speak("sys", "usr", session_id: "a")
        assert {:ok, "Brenna Holt"} = TalkStub.introduced("intro", ["Brenna Holt"], [])

        assert_received {:jev_read, "greet", _menu}
        assert_received {:llm_speak, "sys", "usr"}
        assert_received {:jev_names, "intro", ["Brenna Holt"]}
        refute_received {:jev_read, "other", _menu}
      end)

    task_b =
      Task.async(fn ->
        TalkStub.put(
          pid: self(),
          reads: %{"greet" => %{verb: "/look"}},
          lines: ["Line B1"],
          names: %{"intro" => "Marit Harrow"}
        )

        send(parent, {:ready, :b})
        assert_receive :go

        assert {:ok, %{verb: "/look"}} = TalkStub.read("greet", %{verbs: []}, session_id: "b")
        assert {:ok, "Line B1"} = TalkStub.speak("sys", "usr", session_id: "b")
        assert {:ok, "Marit Harrow"} = TalkStub.introduced("intro", ["Marit Harrow"], [])

        assert_received {:jev_read, "greet", _menu}
        assert_received {:llm_speak, "sys", "usr"}
        assert_received {:jev_names, "intro", ["Marit Harrow"]}
      end)

    assert_receive {:ready, :a}
    assert_receive {:ready, :b}
    send(task_a.pid, :go)
    send(task_b.pid, :go)

    Task.await(task_a)
    Task.await(task_b)
  end

  test "spawned child processes inherit stub configuration via $callers" do
    TalkStub.put(
      pid: self(),
      reads: %{"look around" => %{verb: "/look"}},
      lines: ["First child line", "Second child line"],
      names: %{"who" => "Brenna Holt"},
      delay_ms: 5
    )

    child =
      Task.async(fn ->
        assert TalkStub.delay_ms() == 5
        assert {:ok, %{verb: "/look"}} = TalkStub.read("look around", %{verbs: []}, [])
        assert {:ok, "First child line"} = TalkStub.speak("s", "u", [])
        assert {:ok, "Brenna Holt"} = TalkStub.introduced("who", ["Brenna Holt"], [])
      end)

    Task.await(child)

    assert_received {:jev_read, "look around", _menu}
    assert_received {:llm_speak, "s", "u"}
    assert_received {:jev_names, "who", ["Brenna Holt"]}

    # The line popped by the child advances the parent's list.
    assert {:ok, "Second child line"} = TalkStub.speak("s", "u", [])
  end

  test "stub entry is cleaned up automatically when the configuring process exits" do
    {pid, ref} =
      spawn_monitor(fn ->
        TalkStub.put(reads: %{"temp" => %{verb: "/look"}})
      end)

    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
    # Synchronize with the TalkStub GenServer so its :DOWN handler has run.
    _ = :sys.get_state(TalkStub)

    assert :ets.lookup(TalkStub, pid) == []
  end
end
