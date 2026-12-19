defmodule TalesForgeWeb.AppComponentsTest do
  @moduledoc false
  # The environment badge and the lives-on link (admin split, 2026-10-10).
  # Sets the global app name, so not async.
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Game.Sessions
  alias TalesForgeWeb.AppComponents

  doctest TalesForgeWeb.AppComponents

  setup do
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :app_name) end)
  end

  describe "env_badge/1" do
    test "names the role, colours it, and shows the short commit" do
      html = render_component(&AppComponents.env_badge/1, role: :production, sha: "abcdef1234567")
      assert html =~ "PRODUCTION"
      assert html =~ "abcdef1"
      refute html =~ "abcdef12"
      assert html =~ "bg-red-700"

      html = render_component(&AppComponents.env_badge/1, role: :playtest, sha: nil)
      assert html =~ "PLAYTEST"
      assert html =~ "bg-amber-300"

      assert render_component(&AppComponents.env_badge/1, role: :local) =~ "LOCAL"
    end
  end

  describe "lives_on/1" do
    test "links to the home app, and shows nothing where the page lives" do
      for role <- [:playtest, :production] do
        html =
          render_component(&AppComponents.lives_on/1,
            area: :board,
            path: "/admin/founders/decisions",
            what: "The decision queue",
            role: role
          )

        assert html =~ ~s(href="https://whyse-workflow.fly.dev/admin/founders/decisions")
        assert html =~ "The decision queue lives on Workflow ↗"
      end

      assert render_component(&AppComponents.lives_on/1,
               area: :playtest_runs,
               path: "/admin/play/runs",
               what: "Playtest runs",
               role: :playtest
             ) =~ ~r/^\s*$/
    end
  end

  describe "the badge is a label, with no switch to the other app" do
    setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

    test "on production and playtest the badge has no link", %{conn: conn} do
      for app <- ["tales-forge", "tales-forge-playtest"] do
        Application.put_env(:ex_tales_forge, :app_name, app)

        for path <- ["/admin", "/admin/play/sessions", "/admin/operate/costs"] do
          {:ok, view, _html} = live(conn, path)
          assert has_element?(view, "span#env-badge")
          refute has_element?(view, "a#env-badge")
          refute has_element?(view, "#env-badge", "⇄")
          refute render(view) =~ "Same page on"
        end
      end
    end

    test "the player home and play header have no playtest link, even for a team member", %{
      conn: conn
    } do
      {:ok, session} =
        Sessions.create_session(%{name: "Switch test", adventure_id: "tin_valley"})

      # Production would previously put a playtest href on these pages.
      Application.put_env(:ex_tales_forge, :app_name, "tales-forge")

      {:ok, _view, play_html} = live(conn, ~p"/play/#{session.id}")
      assert play_html =~ ~s(href="/admin/play/sessions/#{session.id}")
      refute play_html =~ ~r/href="[^"]*playtest/
      refute play_html =~ "play-env-badge"

      {:ok, _view, home_html} = live(conn, ~p"/")
      assert home_html =~ ~s(href="/admin")
      refute home_html =~ ~r/href="[^"]*playtest/
      refute home_html =~ ~s(id="env-badge")
    end
  end

  describe "on the pages" do
    setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

    test "every admin page has the badge, and the home links to playtest runs", %{conn: conn} do
      Application.put_env(:ex_tales_forge, :app_name, "tales-forge")
      {:ok, view, _html} = live(conn, ~p"/admin/play/sessions")
      assert has_element?(view, ~s(#env-badge[data-role="production"]), "PRODUCTION")

      {:ok, view, _html} = live(conn, ~p"/admin")
      assert has_element?(view, "#env-badge", "PRODUCTION")
      refute has_element?(view, "#lives-on-board")

      assert has_element?(
               view,
               ~s(#lives-on-runs[href="https://tales-forge-playtest.fly.dev/admin/play/runs"]),
               "Playtest runs lives on playtest ↗"
             )
    end

    test "on playtest the badge says so and the home does not link to the idea board", %{
      conn: conn
    } do
      Application.put_env(:ex_tales_forge, :app_name, "tales-forge-playtest")
      {:ok, view, _html} = live(conn, ~p"/admin")
      assert has_element?(view, ~s(#env-badge[data-role="playtest"]), "PLAYTEST")
      refute has_element?(view, "#lives-on-board")
    end

    test "telemetry has no link to the other app", %{conn: conn} do
      Application.put_env(:ex_tales_forge, :app_name, "tales-forge")
      html = conn |> get("/admin/operate/telemetry/home") |> html_response(200)

      refute html =~ "telemetry-other-app"
      refute html =~ "Same page on"
    end
  end
end
