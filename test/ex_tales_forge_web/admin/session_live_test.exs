defmodule TalesForgeWeb.AdminLive.SessionLiveTest do
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Ecto.Query

  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Ops.Admin
  alias TalesForge.Repo

  setup %{conn: conn} do
    {:ok, conn: log_in_admin(conn)}
  end

  test "clear incomplete deletes only 0-turn games older than 24 hours", %{conn: conn} do
    stale = game("Stale Incomplete", 25)
    recent = game("Recent Incomplete", 2)
    played = game("Played Game", 48, turns: 1)

    {:ok, view, html} = live(conn, ~p"/admin/play/sessions")
    assert has_element?(view, "tr", "Stale Incomplete")
    assert has_element?(view, "tr", "Played Game")
    refute html =~ "Recent Incomplete"
    assert has_element?(view, "#clear-incomplete", "Clear incomplete (1)")

    assert view |> element("#clear-incomplete") |> render() =~
             "Delete 1 incomplete game older than 24 hours?"

    html = render_click(view, "clear_incomplete")

    refute Repo.get(GameSession, stale.id)
    refute html =~ "Stale Incomplete"
    assert Repo.get(GameSession, recent.id)
    refute html =~ "Recent Incomplete"
    assert Repo.get(GameSession, played.id)
    assert has_element?(view, "tr", "Played Game")
    assert html =~ "Deleted 1 incomplete game."
    refute has_element?(view, "#clear-incomplete")
  end

  defp game(name, hours_ago, opts \\ []) do
    {:ok, session} = Sessions.create_session(%{name: name})

    if Keyword.get(opts, :turns, 0) > 0 do
      Repo.insert!(%Turn{game_session_id: session.id, turn_number: 1, player_action: "I look"})
    end

    age(session, hours_ago)
    session
  end

  defp age(session, hours_ago) do
    at = DateTime.utc_now() |> DateTime.add(-hours_ago, :hour) |> DateTime.truncate(:second)
    Repo.update_all(from(s in GameSession, where: s.id == ^session.id), set: [updated_at: at])
  end

  test "dashboard renders", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/admin")
    assert html =~ "Admin home"
    assert html =~ "Sessions"
  end

  test "sessions index lists session", %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "Admin Live Test"})
    age(session, 25)

    {:ok, _view, html} = live(conn, ~p"/admin/play/sessions")
    assert html =~ "Admin Live Test"
    assert html =~ session.status
  end

  test "session show and delete", %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "Delete Live Test"})

    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}")
    assert render(view) =~ "Delete Live Test"

    render_click(view, "delete")
    assert_redirect(view, ~p"/admin/play/sessions")
  end

  test "the session form saves name and status to the database", %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "Form Before"})
    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}")

    view
    |> form("#session-form", session: %{name: "Form After", status: "paused"})
    |> render_submit()

    assert render(view) =~ "Session updated."
    saved = Admin.get_session!(session.id)
    assert saved.name == "Form After"
    assert saved.status == "paused"
  end

  test "the session form shows validation errors and saves nothing", %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "Keep Me"})
    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}")

    html =
      view
      |> form("#session-form", session: %{name: ""})
      |> render_change()

    assert html =~ "can&#39;t be blank"

    view
    |> form("#session-form", session: %{name: ""})
    |> render_submit()

    refute render(view) =~ "Session updated."
    assert Admin.get_session!(session.id).name == "Keep Me"
  end

  test "saving world state keeps the session form in sync", %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "World Form"})
    # The player character is stored in its row and its goods on the fact
    # chronicle, so an edit without it keeps it.
    character = Admin.get_session!(session.id).world_state["character"]
    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}")

    view
    |> form("form[phx-submit=save_world_state]", %{world_state_json: ~s({"location_id": "x"})})
    |> render_submit()

    assert render(view) =~ "World state saved."

    assert Admin.get_session!(session.id).world_state == %{
             "location_id" => "x",
             "character" => character
           }

    view
    |> form("#session-form", session: %{name: "World Form 2"})
    |> render_submit()

    saved = Admin.get_session!(session.id)
    assert saved.name == "World Form 2"
    assert saved.world_state == %{"location_id" => "x", "character" => character}
  end

  # Gentry, playtest a1c02a9: after "Save world state" the only feedback was a
  # toast that hid itself, and an invalid edit showed a raw Jason.DecodeError.
  test "saving world state says when, next to the button", %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "Saved At"})
    {:ok, view, html} = live(conn, ~p"/admin/play/sessions/#{session.id}")
    refute html =~ "Saved at"

    html =
      view
      |> form("form[phx-submit=save_world_state]", %{world_state_json: ~s({"location_id": "y"})})
      |> render_submit()

    assert Admin.get_session!(session.id).world_state["location_id"] == "y"
    saved_at = view |> element("#world-state-saved-at") |> render()
    assert saved_at =~ ~r/Saved at \d\d:\d\d/
    assert saved_at =~ ~r/datetime="\d{4}-\d\d-\d\dT[\d:.]+Z"/
    assert html =~ "World state saved."
  end

  test "invalid world state JSON says where, in plain words, and saves nothing", %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "Bad JSON"})
    before = Admin.get_session!(session.id).world_state
    {:ok, view, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}")

    html =
      view
      |> form("form[phx-submit=save_world_state]", %{world_state_json: ~s({"location_id": x})})
      |> render_submit()

    assert html =~ "Invalid JSON at position 17"
    refute html =~ "DecodeError"
    refute html =~ "Saved at"
    assert Admin.get_session!(session.id).world_state == before
  end
end
