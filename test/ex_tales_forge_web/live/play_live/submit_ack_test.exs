defmodule TalesForgeWeb.PlayLive.SubmitAckTest do
  # Issue #1053: the play page acknowledges a submit before the slow work, the
  # input is disabled while the submit runs, and a reload while a chronicle
  # reply is in flight shows the pending action and the reply when it ends.
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Characters
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions

  setup %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Submit Ack Tin Valley", adventure_id: "tin_valley"})

    {me, _marked, _list} = Characters.bookmarks(session.id)
    TalesForge.DataCase.clear_chronicle!(session.id)
    Instance.chronicle(session.id, {:seed, world(me)})
    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{"look" => "/look"})
    Application.put_env(:ex_tales_forge, :chronicle_talk_lines, ["Lanterns sway over the bar."])

    on_exit(fn ->
      Application.delete_env(:ex_tales_forge, :chronicle_talk_reads)
      Application.delete_env(:ex_tales_forge, :chronicle_talk_lines)
    end)

    %{conn: log_in_admin(conn), session: session}
  end

  # A slow Jev read and narrator, so the reply is still in flight after the submit.
  defp slow_reply do
    Application.put_env(:ex_tales_forge, :chronicle_talk_delay_ms, 1500)
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :chronicle_talk_delay_ms) end)
  end

  test "send_message pushes submit_received before the chronicle reply is resolved",
       %{conn: conn, session: session} do
    slow_reply()
    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")
    view |> form("#action-form", %{message: "look"}) |> render_submit()

    assert_push_event(view, "submit_received", %{})
    refute render(view) =~ "Lanterns sway over the bar."

    assert_eventually(fn -> render(view) =~ "Lanterns sway over the bar." end)
  end

  test "while a submit is handled, the rendered input is disabled", %{
    conn: conn,
    session: session
  } do
    slow_reply()
    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")
    view |> form("#action-form", %{message: "look"}) |> render_submit()

    assert has_element?(view, "input[name=message][disabled]")
    assert has_element?(view, "#act-button[disabled]", "GM is writing…")
    assert has_element?(view, "#entries-pending-player", "look")

    assert_eventually(fn -> not has_element?(view, "input[name=message][disabled]") end)
    refute has_element?(view, "#entries-pending-player")
  end

  test "a reload during a slow reply shows the pending action, then the reply, with no resend",
       %{conn: conn, session: session} do
    slow_reply()
    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")
    view |> form("#action-form", %{message: "look"}) |> render_submit()
    GenServer.stop(view.pid)

    {:ok, reloaded, _html} = live(conn, ~p"/play/#{session.id}")
    assert has_element?(reloaded, "#entries-pending-player", "look")
    assert has_element?(reloaded, "input[name=message][disabled]")

    assert_eventually(fn ->
      has_element?(reloaded, "[id$='-gm']", "Lanterns sway over the bar.")
    end)

    refute has_element?(reloaded, "#entries-pending-player")
    refute has_element?(reloaded, "input[name=message][disabled]")

    {:ok, again, html} = live(conn, ~p"/play/#{session.id}")
    assert html =~ "Lanterns sway over the bar."
    refute has_element?(again, "input[name=message][disabled]")
  end

  test "a reply interrupted by a killed task shows a failure line after the reload",
       %{conn: conn, session: session} do
    Application.put_env(:ex_tales_forge, :chronicle_talk_pid, self())
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :chronicle_talk_pid) end)
    slow_reply()
    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")
    view |> form("#action-form", %{message: "look"}) |> render_submit()
    # Wait until the task has left the Repo and is sleeping in the slow model
    # call; killing it mid-query tears down the shared SQL sandbox owner.
    assert_receive {:jev_read_started, "look"}, 2_000
    [{task, _}] = Registry.lookup(TalesForge.World.Registry, {:play_submit, session.id})
    ref = Process.monitor(task)
    GenServer.stop(view.pid)

    # The machine stopped while the reply was in flight: the task is gone.
    Task.Supervisor.terminate_child(TalesForge.TaskSupervisor, task)
    assert_receive {:DOWN, ^ref, :process, ^task, _reason}

    {:ok, reloaded, html} = live(conn, ~p"/play/#{session.id}")
    assert html =~ "The Game Master did not finish your last action. Say it again."
    refute has_element?(reloaded, "input[name=message][disabled]")
  end

  defp assert_eventually(fun, tries \\ 60) do
    cond do
      fun.() -> :ok
      tries == 0 -> flunk("condition did not hold in time")
      true -> Process.sleep(100) && assert_eventually(fun, tries - 1)
    end
  end

  defp world(me) do
    [
      %{"fact" => "thing", "id" => me, "name" => "Me", "kind" => "person"},
      %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
      %{"fact" => "at", "thing" => me, "place" => "inn"},
      %{"fact" => "at", "thing" => "brenna", "place" => "inn"}
    ]
  end
end
