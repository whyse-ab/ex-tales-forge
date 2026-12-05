defmodule TalesForgeWeb.HomeLiveTest do
  use TalesForgeWeb.ConnCase

  import Phoenix.LiveViewTest

  alias TalesForge.GameSessions

  test "GET / renders the home live view for a team member", %{conn: conn} do
    conn = conn |> log_in_admin() |> get(~p"/")
    assert html_response(conn, 200) =~ "Your adventures await"
  end

  test "offers only Tin Valley, with its blurb and both ways in", %{conn: conn} do
    {:ok, view, html} = conn |> log_in_admin() |> live(~p"/")

    assert Regex.scan(~r/id="new-([a-z_]+)"/, html, capture: :all_but_first) == [["tin_valley"]]

    assert has_element?(view, "#new-tin_valley", "Tin Valley")

    assert has_element?(
             view,
             "#new-tin_valley",
             "A mining valley, an orc nest and a guild in a hurry."
           )

    assert has_element?(
             view,
             ~s(#create-tin_valley[href="/new/tin_valley"]),
             "Create a character"
           )

    assert has_element?(view, "#quick-tin_valley", "Quick start as Elara")
    refute html =~ "Crossroads"
  end

  test "the home page speaks to players: no tech words, no price promise", %{conn: conn} do
    {:ok, _view, html} = conn |> log_in_admin() |> live(~p"/")
    text = html |> LazyHTML.from_document() |> LazyHTML.query("main") |> LazyHTML.text()

    for banned <- ["BEAM", "LiveView", "LLM", "prompt", "d20", "first character is free"] do
      refute text =~ banned
    end
  end

  test "quick start names the session after the adventure", %{conn: conn} do
    {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

    view |> element("#quick-tin_valley") |> render_click()
    {path, _flash} = assert_redirect(view)
    "/play/" <> session_id = path

    session = GameSessions.get_session!(session_id)
    assert session.name == "Tin Valley"
    assert session.world_state["adventure_id"] == "tin_valley"
  end

  test "a world that is not offered starts no new tale", %{conn: conn} do
    {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

    for adventure <- ["crossroads_ledger", "nope"] do
      assert render_hook(view, "new_session", %{"adventure" => adventure}) =~
               "Could not start a new session."
    end

    assert GameSessions.list_sessions() == []
  end

  test "a hidden world is no way into character creation either", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/", flash: %{"error" => "Unknown adventure."}}}} =
             conn |> log_in_admin() |> live(~p"/new/crossroads_ledger")
  end

  test "a session already in a hidden world is listed and keeps playing", %{conn: conn} do
    conn = log_in_admin(conn)

    {:ok, session} =
      GameSessions.create_session(%{name: "Old Crossroads", adventure_id: "crossroads_ledger"})

    {:ok, _view, html} = live(conn, ~p"/")
    assert html =~ "Old Crossroads"
    assert html =~ ~s(href="/play/#{session.id}")

    {:ok, _view, html} = live(conn, ~p"/play/#{session.id}")
    assert html =~ "Marta"

    assert {:ok, %{status: :processing}} =
             GameSessions.submit_message(session.id, "search the inn")

    assert GameSessions.get_session!(session.id).world_state["adventure_id"] ==
             "crossroads_ledger"
  end

  describe "Admin link and environment badge" do
    test "a team member sees both, in the header and per session", %{conn: conn} do
      {:ok, _} = GameSessions.create_session(%{name: "A tale", adventure_id: "tin_valley"})
      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

      assert has_element?(view, ~s(header a[href="/admin"]), "Admin")
      assert has_element?(view, "header [data-role]")
      assert has_element?(view, ~s(a[href^="/admin/play/sessions/"]), "Admin")
    end

    test "the layout without an admin shows neither" do
      html =
        render_component(&TalesForgeWeb.Layouts.app/1,
          flash: %{},
          inner_block: [%{__slot__: :inner_block, inner_block: fn _, _ -> "body" end}]
        )

      assert html =~ "Tales Forge"
      refute html =~ ~s(href="/admin")
      refute html =~ "data-role"
    end
  end
end
