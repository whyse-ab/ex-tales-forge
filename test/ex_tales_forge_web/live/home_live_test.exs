defmodule TalesForgeWeb.HomeLiveTest do
  use TalesForgeWeb.ConnCase

  import Phoenix.LiveViewTest

  alias TalesForge.GameSessions

  test "GET / renders the home live view for a team member", %{conn: conn} do
    conn = conn |> log_in_admin() |> get(~p"/")
    assert html_response(conn, 200) =~ "Your adventures await"
  end

  test "lists each adventure in order with its blurb and both ways in", %{conn: conn} do
    {:ok, view, html} = conn |> log_in_admin() |> live(~p"/")

    assert [tin, crossroads] = Regex.scan(~r/id="new-([a-z_]+)"/, html, capture: :all_but_first)
    assert {tin, crossroads} == {["tin_valley"], ["crossroads_ledger"]}

    assert has_element?(view, "#new-tin_valley", "Tin Valley")

    assert has_element?(
             view,
             "#new-tin_valley",
             "A mining valley, an orc nest and a guild in a hurry."
           )

    assert has_element?(view, "#new-crossroads_ledger", "Crossroads Hamlet")
    assert has_element?(view, "#new-crossroads_ledger", "A missing ledger at a roadside inn.")

    for id <- ["tin_valley", "crossroads_ledger"] do
      assert has_element?(view, ~s(#create-#{id}[href="/new/#{id}"]), "Create a character")
      assert has_element?(view, "#quick-#{id}", "Quick start as Elara")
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

  test "an unknown adventure starts Crossroads, as before", %{conn: conn} do
    {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

    render_hook(view, "new_session", %{"adventure" => "nope"})
    {path, _flash} = assert_redirect(view)
    "/play/" <> session_id = path

    session = GameSessions.get_session!(session_id)
    assert session.name == "Crossroads Hamlet"
    assert session.world_state["adventure_id"] == "crossroads_ledger"
  end
end
