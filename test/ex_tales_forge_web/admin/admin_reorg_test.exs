defmodule TalesForgeWeb.AdminLive.AdminReorgTest do
  @moduledoc """
  The admin area grouped by purpose (decision 2026-10-10): every old admin URL
  redirects to its new place (query and trailing slash kept, sign-in first),
  the nav shows the groups, and the admin home shows
  one card per section.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Accounts.AdminPaths
  alias TalesForgeWeb.AdminSections

  doctest TalesForge.Accounts.AdminPaths
  doctest TalesForgeWeb.AdminSections

  @run_id "761713eb-b3cd-4460-b4d0-34c7ba6f777c"

  # Every old admin URL (one per route) and where it lives now.
  @redirects [
    {"/admin/sessions", "/admin/play/sessions"},
    {"/admin/sessions/abc", "/admin/play/sessions/abc"},
    {"/admin/sessions/abc/npcs", "/admin/play/sessions/abc/npcs"},
    {"/admin/sessions/abc/npcs/marta", "/admin/play/sessions/abc/npcs/marta"},
    {"/admin/sessions/abc/turns", "/admin/play/sessions/abc/turns"},
    {"/admin/playtest", "/admin/play/runs"},
    {"/admin/playtest/#{@run_id}", "/admin/play/runs/#{@run_id}"},
    {"/admin/costs", "/admin/operate/costs"},
    {"/admin/oban", "/admin/operate/telemetry"},
    {"/admin/oban/home", "/admin/operate/telemetry/home"}
  ]

  describe "old URLs" do
    setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

    test "every old admin URL redirects to its new place (302)", %{conn: conn} do
      for {old, new} <- @redirects do
        conn = get(conn, old)
        assert conn.status == 302, "#{old} answered #{conn.status}"
        assert redirected_to(conn) == new, "#{old} went to #{redirected_to(conn)}"
        assert AdminPaths.canonical(old) == new
      end
    end

    test "the query string and a trailing slash are kept", %{conn: conn} do
      assert redirected_to(get(conn, "/admin/playtest/#{@run_id}?tab=turns")) ==
               "/admin/play/runs/#{@run_id}?tab=turns"

      assert redirected_to(get(conn, "/admin/sessions/")) == "/admin/play/sessions/"
    end

    test "every redirect target is a real page", %{conn: conn} do
      for new <- [
            "/admin/play/sessions",
            "/admin/play/runs",
            "/admin/operate/costs"
          ] do
        assert conn |> get(new) |> html_response(200), "#{new} is not a page"
      end

      assert {:ok, _view, _html} = live(conn, "/admin/operate/telemetry/home")
    end

    test "unchanged URLs are not redirected", %{conn: conn} do
      assert conn |> get("/admin") |> html_response(200)

      assert AdminPaths.canonical("/admin/code-docs/") == "/admin/code-docs/"
    end

    test "old decision URLs go to the Workflow app, signed in or not", %{conn: conn} do
      for c <- [conn, build_conn()] do
        assert redirected_to(get(c, "/admin/decisions/d-008")) ==
                 "https://whyse-workflow.fly.dev/admin/founders/decisions/d-008"
      end
    end

    test "signed out, an old URL goes to the sign-in first, not to the page" do
      for {old, _new} <- @redirects do
        assert build_conn() |> get(old) |> redirected_to() =~ ~r{^/admin/login(\?|$)},
               "#{old} skipped the sign-in"
      end
    end
  end

  describe "nav and home" do
    setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

    test "the nav groups the pages by purpose", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/play/sessions")

      for {group, label} <- [
            {"team", "Presentation"},
            {"play", "Playtest runs"},
            {"play", "Game sessions"},
            {"operate", "Costs"},
            {"operate", "Telemetry and AI calls"},
            {"develop", "Code docs"}
          ] do
        assert has_element?(view, "#admin-nav-#{group} a", label), "#{label} not in #{group}"
      end

      html = render(view)

      for gone <- ["Decision queue", "Decision log", "Roadmap 2027", "Session versus canon"],
          do: refute(html =~ gone)

      refute has_element?(view, ~s(#admin-nav a[href*="/admin/docs"]))

      assert has_element?(view, ~s(#admin-nav-play a[aria-current="page"]), "Game sessions")
    end

    test "the home shows each section as a card with one line and its links", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin")

      for section <- AdminSections.sections() do
        assert has_element?(view, "#section-#{section.id} h3", section.title)
        assert has_element?(view, "#section-#{section.id} p", section.line)

        for item <- section.items,
            do: assert(has_element?(view, "#section-#{section.id} a", item.label))
      end

      assert has_element?(view, "#at-a-glance", "Turns")
      assert has_element?(view, ~s(#section-operate a[target="_blank"]), "Logs (production)")

      assert has_element?(
               view,
               ~s(#section-play a[href="/admin/play/runs#batch-character-changes"])
             )
    end

    test "every section has a one-line summary and every item a path" do
      for section <- AdminSections.sections() do
        refute section.line =~ "\n"
        assert section.items != []
        for item <- section.items, do: assert(String.starts_with?(item.path, ["/", "https://"]))
      end

      keys = for s <- AdminSections.sections(), i <- s.items, i[:key], do: i.key
      assert keys == Enum.uniq(keys)
    end
  end
end
