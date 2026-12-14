defmodule TalesForgeWeb.AdminLive.CharacterLiveTest do
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  alias TalesForge.Characters.People

  alias TalesForge.Turn.Sessions

  setup %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "NPC Live Test"})
    [npc | _] = People.list(session.id)

    {:ok, conn: log_in_admin(conn), session: session, npc: npc}
  end

  test "index links to an NPC page that renders it", %{conn: conn, session: session, npc: npc} do
    {:ok, index, _html} = live(conn, ~p"/admin/play/sessions/#{session.id}/characters")
    path = ~p"/admin/play/sessions/#{session.id}/characters/#{npc.npc_id}"
    assert has_element?(index, ~s(a[href="#{path}"]))

    {:ok, view, html} = live(conn, path)
    assert html =~ npc.npc_id
    refute html =~ "Disposition"
    assert has_element?(view, "textarea#runtime_json")
  end

  test "saving runtime state keeps the page working", %{conn: conn, session: session, npc: npc} do
    {:ok, view, _html} =
      live(conn, ~p"/admin/play/sessions/#{session.id}/characters/#{npc.npc_id}")

    view
    |> form("form[phx-submit=save_runtime]", %{runtime_json: ~s({"mood": "wary"})})
    |> render_submit()

    assert render(view) =~ "Runtime state saved."
    assert People.get(session.id, npc.npc_id).runtime_state["mood"] == "wary"
  end

  test "the page names its session", %{conn: conn, session: session, npc: npc} do
    {:ok, view, _html} =
      live(conn, ~p"/admin/play/sessions/#{session.id}/characters/#{npc.npc_id}")

    text = view |> element("#npc-session") |> render()
    assert text =~ session.id
    assert text =~ "NPC Live Test"
  end

  test "saving a copy older than the row is refused and the page reloads",
       %{conn: conn, session: session, npc: npc} do
    {:ok, view, _html} =
      live(conn, ~p"/admin/play/sessions/#{session.id}/characters/#{npc.npc_id}")

    # A turn is played while the page is open.
    People.update!(npc, Map.put(npc.runtime_state, "note", "turn played"))

    html =
      view
      |> form("form[phx-submit=save_runtime]", %{runtime_json: ~s({"mood": "wary"})})
      |> render_submit()

    assert html =~ "Not saved"
    current = People.get(session.id, npc.npc_id)
    assert current.runtime_state["mood"] == npc.runtime_state["mood"]
    assert view |> element("textarea#runtime_json") |> render() =~ "turn played"

    view
    |> form("form[phx-submit=save_runtime]", %{runtime_json: ~s({"mood": "wary"})})
    |> render_submit()

    assert People.get(session.id, npc.npc_id).runtime_state["mood"] == "wary"
  end

  test "an NPC from another session redirects instead of crashing", %{conn: conn, npc: npc} do
    {:ok, other} = Sessions.create_session(%{name: "Other session"})
    # Make sure the other session really has no NPC with this slug.
    for n <- People.list(other.id), n.npc_id == npc.npc_id do
      TalesForge.Repo.delete!(n.row)
    end

    assert {:error, {:live_redirect, %{to: to, flash: flash}}} =
             live(conn, ~p"/admin/play/sessions/#{other.id}/characters/#{npc.npc_id}")

    assert to == ~p"/admin/play/sessions/#{other.id}/characters"
    assert flash["error"] =~ "No character"
  end

  test "an unknown NPC slug redirects instead of crashing", %{conn: conn, session: session} do
    assert {:error, {:live_redirect, %{to: to}}} =
             live(conn, ~p"/admin/play/sessions/#{session.id}/characters/no_such_npc")

    assert to == ~p"/admin/play/sessions/#{session.id}/characters"
  end
end
