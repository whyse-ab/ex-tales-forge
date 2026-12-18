defmodule TalesForgeWeb.PlayLive.LostSubmitTest do
  # Issues #672, #676 and #675: a reload while a turn runs keeps the input
  # disabled and shows the turn when it ends; a second submit while a turn
  # job is unfinished starts no other turn; PubSub starts before Oban.
  use TalesForgeWeb.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest

  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.Workers.ProcessTurn

  setup %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Lost Submit Tin Valley", adventure_id: "tin_valley"})

    %{conn: log_in_admin(conn), session: session}
  end

  defp unfinished_turn_job(session) do
    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, job} =
        %{session_id: session.id, raw_action: "look", player_action: %{}}
        |> ProcessTurn.new()
        |> Oban.insert()

      job
    end)
  end

  defp turn_jobs(session) do
    Repo.aggregate(
      from(j in Oban.Job,
        where: j.worker == "TalesForge.Workers.ProcessTurn",
        where: fragment("?->>'session_id'", j.args) == ^session.id
      ),
      :count
    )
  end

  test "mount while a turn job is unfinished disables the input; :turn_completed shows the turn and unlocks",
       %{conn: conn, session: session} do
    unfinished_turn_job(session)

    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")

    assert has_element?(view, "input[name=message][disabled]")
    assert has_element?(view, "#act-button[disabled]", "GM is writing…")

    send(
      view.pid,
      {:turn_completed,
       %{
         world_state: session.world_state,
         llm_source: "mock",
         entries: [
           %{id: "t1-player", role: "player", text: "look"},
           %{id: "t1-gm", role: "gm", text: "Rain falls on the square."}
         ]
       }}
    )

    assert has_element?(view, "#entries-t1-gm", "Rain falls on the square.")
    refute has_element?(view, "input[name=message][disabled]")
    assert has_element?(view, "#act-button:not([disabled])", "Write")
  end

  test "a reload after the turn job finished starts with the input enabled",
       %{conn: conn, session: session} do
    job = unfinished_turn_job(session)
    Repo.update_all(from(j in Oban.Job, where: j.id == ^job.id), set: [state: "completed"])

    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")

    refute has_element?(view, "input[name=message][disabled]")
  end

  test "a second submit while a turn job is unfinished starts no other turn",
       %{conn: conn, session: session} do
    unfinished_turn_job(session)
    assert turn_jobs(session) == 1

    assert {:error, :turn_in_progress} = Sessions.submit_message(session.id, "look around")

    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")
    # A second tab can still send the event while its input is enabled.
    render_submit(view, "send_message", %{"message" => "look around"})

    assert turn_jobs(session) == 1
    assert Repo.aggregate(from(t in Turn, where: t.game_session_id == ^session.id), :count) == 0
    assert has_element?(view, "input[name=message][disabled]")
  end

  test "the turn job is unique per session while it is unfinished", %{session: session} do
    first = unfinished_turn_job(session)

    Oban.Testing.with_testing_mode(:manual, fn ->
      args = %{session_id: session.id, raw_action: "wait", player_action: %{}}
      assert {:ok, %{conflict?: true}} = args |> ProcessTurn.new() |> Oban.insert()

      Repo.update_all(from(j in Oban.Job, where: j.id == ^first.id), set: [state: "completed"])
      assert {:ok, %{conflict?: false}} = args |> ProcessTurn.new() |> Oban.insert()
    end)
  end

  test "a submit tells the page that it arrived", %{conn: conn, session: session} do
    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")
    view |> form("#action-form", %{message: "look around"}) |> render_submit()
    assert_push_event(view, "submit_received", %{})
  end

  test "PubSub starts before Oban, so it stops after Oban on shutdown" do
    source = File.read!("lib/ex_tales_forge/application.ex")
    {pubsub, _} = :binary.match(source, "{Phoenix.PubSub,")
    {oban, _} = :binary.match(source, "{Oban,")
    assert pubsub < oban
  end
end
