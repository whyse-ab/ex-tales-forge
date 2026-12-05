defmodule TalesForgeWeb.CreationQueueTest do
  @moduledoc """
  No line is lost on the creation page (`TalesForgeWeb.CreationLive.Queue`,
  #749 live check): a line or Begin while the GM thinks waits for the answer,
  a lost answer is asked again once on mount, a refused line is said, and the
  foot shows "Reconnecting…" and keeps the typed words. No model is called.
  """
  # The scripted GM keeps its replies in :persistent_term, so not async.
  use TalesForgeWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias TalesForge.CharacterDrafts
  alias TalesForge.CreationGmStub

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp talk(conn, path \\ "/new/tin_valley") do
    {:ok, view, _html} = live(conn, path)

    if has_element?(view, "#creation-prologue button"),
      do: render_click(element(view, "#creation-prologue button"))

    view
  end

  defp submit(view, text),
    do: view |> form("#creation-form", %{"line" => text}) |> render_submit()

  defp stored(id) do
    {:ok, draft} = CharacterDrafts.fetch("tf-tester", id, "tin_valley")
    draft
  end

  defp draft_id(view) do
    "/new/tin_valley/" <> id = assert_patch(view)
    id
  end

  # The socket goes away while the GM thinks: the LiveView and its GM task die.
  defp lose(view) do
    Process.flag(:trap_exit, true)
    ref = Process.monitor(view.pid)
    Process.exit(view.pid, :kill)
    assert_receive {:DOWN, ^ref, :process, _, _}
  end

  defp flush_requests do
    receive do
      {:creation_gm_request, _} -> flush_requests()
    after
      0 -> :ok
    end
  end

  # The test config logs warnings only; the say and queue lines are info.
  defp info_log(fun) do
    level = Logger.level()
    Logger.configure(level: :info)

    try do
      capture_log([level: :info], fun)
    after
      Logger.configure(level: level)
    end
  end

  test "a line while the GM thinks is kept, shown, and answered after the first answer", %{
    conn: conn
  } do
    CreationGmStub.install([
      {:hold, CreationGmStub.say("Which road did you come by?")},
      CreationGmStub.say("Both lines heard.")
    ])

    view = talk(conn)
    submit(view, "A miner.")
    assert_receive {:creation_gm_held, gm}
    id = draft_id(view)

    log = info_log(fn -> submit(view, "A dwarf, Kit Vale.") end)
    assert log =~ "creation say draft=#{id} len=18 thinking=true"
    assert log =~ "creation queue waiting"
    refute log =~ "Kit Vale"

    assert has_element?(view, ~s([data-ms-role="player"]), "A dwarf, Kit Vale.")
    assert has_element?(view, "#creation-thinking", "wait their turn")

    send(gm, :release)
    render_async(view)
    render_async(view)

    assert_received {:creation_gm_request, _first}
    assert_received {:creation_gm_request, second}
    assert Enum.take(second.turns, -3) |> Enum.map(&elem(&1, 0)) == [:player, :gm, :player]

    assert [
             {:gm, _opening},
             {:player, "A miner."},
             {:gm, "Which road did you come by?"},
             {:player, "A dwarf, Kit Vale."},
             {:gm, "Both lines heard."}
           ] = stored(id).conversation.turns

    assert stored(id).conversation.player_turns == 2
    assert %{value: "dwarf", set_by: :player, turn: 2} = stored(id).parts["people"]
    refute has_element?(view, "#creation-thinking")
  end

  test "a GM that fails while a line waits apologises, then answers the waiting line", %{
    conn: conn
  } do
    # The GM retries a failed reply once, so two errors make the apology.
    CreationGmStub.install([
      {:hold, {:error, :boom}},
      {:error, :boom},
      CreationGmStub.say("Now I hear you.")
    ])

    view = talk(conn)
    submit(view, "A miner.")
    assert_receive {:creation_gm_held, gm}
    id = draft_id(view)
    submit(view, "Still here.")

    capture_log(fn ->
      send(gm, :release)
      render_async(view)
      render_async(view)
    end)

    assert [
             {:gm, _},
             {:player, "A miner."},
             {:gm, _sorry},
             {:player, "Still here."},
             {:gm, "Now I hear you."}
           ] =
             stored(id).conversation.turns
  end

  test "Begin while the GM thinks waits for the answer, then begins", %{conn: conn} do
    CreationGmStub.install([CreationGmStub.fill(), {:hold, CreationGmStub.say("Go well.")}])
    view = talk(conn)
    submit(view, "Senn, a human man, a warrior, a miner.")
    render_async(view)
    _id = draft_id(view)

    submit(view, "Ready.")
    assert_receive {:creation_gm_held, gm}
    view |> element("#creation-begin") |> render_click()
    assert has_element?(view, "#creation-begin[disabled]", "Beginning after the GM's answer")

    # The redirect comes from the async answer, so the view stops on its own.
    Process.flag(:trap_exit, true)
    send(gm, :release)
    {"/play/" <> _id, _flash} = assert_redirect(view, 2000)
  end

  test "a lost answer is asked again once on mount, and never loops", %{conn: conn} do
    CreationGmStub.install([
      {:hold, CreationGmStub.say("Lost.")},
      {:hold, CreationGmStub.say("Lost again.")}
    ])

    view = talk(conn)
    submit(view, "A miner.")
    assert_receive {:creation_gm_held, _gm}
    id = draft_id(view)
    lose(view)
    assert List.last(stored(id).conversation.turns) == {:player, "A miner."}

    # The reconnect: the same draft, its last line unanswered. Asked again once.
    log = info_log(fn -> send(self(), {:view, talk(conn, "/new/tin_valley/#{id}")}) end)
    assert log =~ "creation queue asked_again draft=#{id}"
    assert_received {:view, view}
    assert_receive {:creation_gm_held, _gm}
    assert stored(id).reasked == 1
    assert has_element?(view, "#creation-thinking")
    lose(view)

    # Lost again: the marker holds, so no third GM call on the next mount.
    flush_requests()
    CreationGmStub.install([CreationGmStub.say("Never asked.")])
    view = talk(conn, "/new/tin_valley/#{id}")
    refute has_element?(view, "#creation-thinking")
    refute_received {:creation_gm_request, _}
  end

  test "a refused line is logged and said, and stays in the box", %{conn: conn} do
    CreationGmStub.install([])
    view = talk(conn)

    log = capture_log(fn -> submit(view, "   ") end)
    assert log =~ "creation say dropped draft=new reason=empty len=3"
    assert render(view) =~ "Write a few words first."
  end

  test "the foot says Reconnecting… while the socket is down and keeps the typed words", %{
    conn: conn
  } do
    view = talk(conn)
    foot = view |> element("#creation-foot") |> render()

    assert foot =~ ~s(phx-disconnected=)
    assert foot =~ ~s(phx-connected=)
    assert foot =~ "inert"
    assert has_element?(view, "#creation-offline[role=status]", "Reconnecting…")

    # LiveView's form recovery sends the typed words back as "line" after a rejoin.
    assert has_element?(view, ~s(#creation-form[phx-change="line"][phx-auto-recover="line"]))
    view |> form("#creation-form", %{"line" => "Half a thought"}) |> render_change()
    assert has_element?(view, ~s(#creation-line[value="Half a thought"]))
  end

  test "the latest GM line is marked once in the margin (hidden there on a phone)", %{conn: conn} do
    CreationGmStub.install([CreationGmStub.say("Which road?")])
    view = talk(conn)
    submit(view, "A miner.")
    render_async(view)

    assert has_element?(view, ~s(#creation-story [data-ms-role="gm"][data-latest]), "Which road?")
    html = view |> element("#creation-story") |> render()
    assert length(String.split(html, "data-latest")) == 2
  end

  describe "a stale page never writes over a newer draft (compare-and-set)" do
    test "a held GM answer from an old page is dropped after a newer page saved", %{conn: conn} do
      CreationGmStub.install([
        {:hold, CreationGmStub.say("The old page's answer.")},
        CreationGmStub.say("The new page's answer.")
      ])

      old = talk(conn)
      submit(old, "A miner.")
      assert_receive {:creation_gm_held, gm}
      id = draft_id(old)

      # A second page on the same draft (a reconnect that kept the old
      # process alive, or another tab) asks again and saves first.
      new = talk(conn, "/new/tin_valley/#{id}")
      render_async(new)
      assert has_element?(new, "#creation-latest", "The new page's answer.")

      log =
        capture_log(fn ->
          send(gm, :release)
          render_async(old)
        end)

      assert log =~ "creation save stale draft=#{id} redo=false"
      turns = stored(id).conversation.turns
      assert {:gm, "The new page's answer."} in turns
      refute Enum.any?(turns, &match?({:gm, "The old page's answer."}, &1))

      # The old page now shows the row as it is, and its next save is not stale.
      assert has_element?(old, "#creation-latest", "The new page's answer.")
      CreationGmStub.install([CreationGmStub.say("Heard.")])
      submit(old, "Still here.")
      render_async(old)
      assert {:player, "Still here."} in stored(id).conversation.turns
    end

    test "a player's line on a stale page is made again on the fresh row", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.say("First."), CreationGmStub.say("Second.")])
      old = talk(conn)
      submit(old, "A miner.")
      render_async(old)
      id = draft_id(old)

      new = talk(conn, "/new/tin_valley/#{id}")
      new |> element("#part-name-change") |> render_click()
      new |> form("#part-name-form", %{"text" => "Brin"}) |> render_submit()

      log = capture_log(fn -> submit(old, "From the old page.") end)
      render_async(old)

      assert log =~ "creation save stale draft=#{id} redo=true"
      draft = stored(id)
      assert {:player, "From the old page."} in draft.conversation.turns
      assert TalesForge.CharacterCreation.Parts.value(draft.parts, "name") == "Brin"
    end
  end

  test "an event while the tale is beginning is ignored and logged by length only" do
    socket = %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, draft_id: "d1", beginning: true}
    }

    log =
      capture_log(fn ->
        assert {:noreply, ^socket} =
                 TalesForgeWeb.CreationLive.handle_event(
                   "say",
                   %{"line" => "secret words"},
                   socket
                 )
      end)

    assert log =~ "creation event dropped reason=beginning event=say draft=d1 len=12"
    refute log =~ "secret"
  end
end
