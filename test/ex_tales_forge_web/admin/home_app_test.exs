defmodule TalesForgeWeb.AdminLive.HomeAppTest do
  @moduledoc false
  # Each thing lives in one place (TalesForge.Ops.Admin.AppRole): playtest runs on
  # playtest. Sets the global app name, so not async.
  use TalesForgeWeb.ConnCase, async: false

  @moduletag :capture_log

  import Phoenix.LiveViewTest

  alias TalesForge.Accounts.AdminPaths
  alias TalesForge.Ops.Config
  alias TalesForge.Ops.Playtest.{Runner, Series}

  @workflow "https://whyse-workflow.fly.dev"
  @playtest "https://tales-forge-playtest.fly.dev"

  @run_id "761713eb-b3cd-4460-b4d0-34c7ba6f777c"
  @playtest_paths ["/admin/play/runs", "/admin/play/runs/#{@run_id}"]

  setup %{conn: conn} do
    on_exit(fn ->
      Application.delete_env(:ex_tales_forge, :app_name)
      Application.delete_env(:ex_tales_forge, :playtest_runner_enabled)
    end)

    {:ok, conn: log_in_admin(conn, "ada@example.com", login: "ada")}
  end

  defp as_app(name), do: Application.put_env(:ex_tales_forge, :app_name, name)

  describe "on playtest" do
    setup do: as_app("tales-forge-playtest")

    test "the founders' pages, decisions and docs redirect to the Workflow app", %{conn: conn} do
      assert_workflow_redirects(conn)
    end

    test "the nav marks production-only pages by their home", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/play/sessions")

      assert has_element?(
               view,
               ~s(#admin-nav a[href="#{@workflow}/admin/founders/decisions"][data-cross-app]),
               "Decision queue (page) (Workflow) ↗"
             )

      assert has_element?(
               view,
               ~s(#admin-nav a[href="#{@workflow}/admin/docs"]),
               "All docs (Workflow) ↗"
             )

      refute has_element?(view, ~s(#admin-nav a[href="#{@workflow}/team"]))
      refute has_element?(view, ~s(#admin-nav a[href="#{@workflow}/team/presentation"]))
      assert has_element?(view, ~s(#admin-nav a[href="/admin/team/presentation"]), "Presentation")
      refute render(view) =~ "↗ (Workflow)"
    end

    test "playtest runs are served here", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/play/runs")

      assert has_element?(view, ~s(#admin-nav a[href="/admin/play/runs"]), "Playtest runs")
      refute has_element?(view, ~s(#admin-nav a[href="/admin/founders/survey"]))
    end

    test "persona runs may start" do
      Application.put_env(:ex_tales_forge, :playtest_runner_enabled, true)
      assert Config.playtest_runner?()
    end
  end

  describe "on production" do
    setup do: as_app("tales-forge")

    test "the founders' pages, decisions and docs redirect to the Workflow app", %{conn: conn} do
      assert_workflow_redirects(conn)
    end

    test "playtest run pages redirect to the same path on playtest", %{conn: conn} do
      for path <- @playtest_paths do
        assert redirected_to(get(conn, path)) == @playtest <> AdminPaths.legacy(path)
        assert redirected_to(get(build_conn(), path)) == @playtest <> AdminPaths.legacy(path)
      end
    end

    test "the old playtest paths go straight to playtest, unchanged", %{conn: conn} do
      for path <- ["/admin/playtest", "/admin/playtest/#{@run_id}?tab=turns"] do
        assert redirected_to(get(conn, path)) == @playtest <> path
      end
    end

    test "live navigation to a playtest page goes to playtest", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/play/sessions")

      assert {:error, {:redirect, %{to: "http://www.example.com/admin/play/runs/" <> @run_id}}} =
               live_redirect(view, to: "/admin/play/runs/#{@run_id}")
    end

    test "the nav links to playtest's runs", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/play/sessions")

      assert has_element?(
               view,
               ~s(#admin-nav a[href="#{@playtest}/admin/playtest"]),
               "Playtest runs (playtest)"
             )

      refute has_element?(view, ~s(#admin-nav a[href="/admin/play/runs"]))
      refute has_element?(view, ~s(#admin-nav a[href="/admin/founders/survey"]))
    end

    test "persona runs and series refuse to start, even with the runner flag on" do
      Application.put_env(:ex_tales_forge, :playtest_runner_enabled, true)

      refute Config.playtest_runner?()
      assert Runner.start("paul", "tin_valley", turn_limit: 1) == {:error, :disabled}

      assert Series.start("s", personas: ["paul"], variants: ["default"], runs: 1) ==
               {:error, :disabled}
    end
  end

  describe "locally (no app name)" do
    test "playtest runs live here", %{conn: conn} do
      assert {:ok, view, _html} = live(conn, ~p"/admin/play/runs")
      assert has_element?(view, ~s(#admin-nav a[href="/admin/play/runs"]))
      refute has_element?(view, ~s(#admin-nav a[href="/admin/founders/survey"]))
    end
  end

  # The Workflow pages moved to the Workflow app (card 5/5): a 307 to the
  # same path there for 30 days, signed in or not, with the query kept.
  defp assert_workflow_redirects(conn) do
    for {path, to} <- [
          {"/team", "/team"},
          {"/admin/founders/decisions", "/admin/founders/decisions"},
          {"/admin/founders/decisions/some-slug", "/admin/founders/decisions/some-slug"},
          {"/admin/docs", "/admin/docs"},
          {"/admin/docs/personas.md", "/admin/docs/personas.md"},
          {"/admin/docs-files/images/a.png", "/admin/docs-files/images/a.png"}
        ] do
      assert redirected_to(get(conn, path), 307) == @workflow <> to, path
      assert redirected_to(get(build_conn(), path), 307) == @workflow <> to, path
    end

    # The old decision path (before the 2026-10-10 regrouping) goes across in
    # one step too (HomeApp, 302).
    assert redirected_to(get(conn, "/admin/decisions")) ==
             @workflow <> "/admin/founders/decisions"
  end
end
