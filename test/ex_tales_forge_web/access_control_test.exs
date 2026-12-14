defmodule TalesForgeWeb.AccessControlTest do
  @moduledoc """
  The game and the admin area are behind GitHub team sign-in. Logged out, `/`
  is the static front door, and every route except the short public list below
  redirects to the sign-in card: `/admin/*` to `/admin/login`, the rest to
  `/sign-in`. No game LiveView can be mounted (so nothing can start an AI call).
  """

  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Phoenix.LiveView.Socket
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForgeWeb.AdminLive.Hooks

  # {verb, path} of every route anyone may call signed out. Adding a route here
  # needs a reason; everything else must require a team member.
  @public [
    # The front door for a visitor (static, no database, no AI call); the home
    # for a team member.
    {:get, "/"},
    # The sign-in card, for players and for the admin pages.
    {:get, "/sign-in"},
    {:get, "/health"},
    {:get, "/manifest.webmanifest"},
    {:get, "/admin/login"},
    {:get, "/admin/auth/github"},
    {:get, "/admin/auth/github/callback"},
    # "Sign in with X" for players (PlayerAuthController), the reviewer code
    # form, the waitlist page, and the privacy and terms pages the X app links to.
    {:get, "/auth/x"},
    {:get, "/auth/x/callback"},
    {:post, "/sign-in/reviewer"},
    {:get, "/waitlist"},
    {:get, "/privacy"},
    {:get, "/terms"},
    {:delete, "/admin/logout"},
    # Machine-to-machine, bearer token (COSTS_PEER_TOKEN); see CostsPeerController.
    {:get, "/internal/costs"},
    # Machine-to-machine, same bearer token: the running commit of this app;
    # see VersionPeerController.
    {:get, "/internal/version"},
    # Playtest's founders online for production's header (OnlinePeerController).
    {:get, "/internal/online"},
    # The product-app API that Workflow reads, bearer token PRODUCT_APP_API_TOKEN
    # (ProductApiController); decision 2026-10-13 "Workflow split 4/5".
    {:get, "/internal/product/costs"},
    {:get, "/internal/product/online"},
    {:get, "/internal/product/running-commits"},
    {:get, "/internal/product/persona-scores"},
    # The bots' read-only game view, bearer token TALES_FORGE_DEBUG_TOKEN
    # (GameDebugController).
    {:get, "/internal/debug/sessions"},
    {:get, "/internal/debug/sessions/:id"},
    # Redirects to /admin/team/presentation, which then requires sign-in.
    {:get, "/team/presentation"}
  ]

  @id Ecto.UUID.generate()

  defp concrete(path), do: String.replace(path, ~r/:[a-z_]+|\*[a-z_]+/, @id)

  # Where a signed-out request to `path` must be sent.
  defp sign_in("/admin" <> _), do: ~r{^/admin/login(\?|$)}
  defp sign_in(_path), do: ~r{^/sign-in(\?|$)}

  describe "logged out" do
    test "representative pages redirect to the sign-in card" do
      for path <- [
            "/new/tin_valley",
            "/play/#{@id}",
            "/admin",
            "/admin/operate/costs",
            "/admin/play/runs",
            "/admin/play/sessions",
            "/admin/operate/telemetry",
            "/admin/code-docs",
            "/admin/code-docs/index.html",
            "/admin/team/presentation"
          ] do
        conn = get(build_conn(), path)
        assert redirected_to(conn) =~ sign_in(path), "#{path} is reachable logged out"
      end
    end

    # Covers routes added later (e.g. character creation) without listing them.
    test "every route in the router outside the public list redirects to login" do
      routes =
        TalesForgeWeb.Router
        |> Phoenix.Router.routes()
        |> Enum.reject(&({&1.verb, &1.path} in @public))
        |> Enum.reject(&(&1.plug == TalesForgeWeb.WorkflowRedirectController))
        # The old decision path goes to the Workflow app, which signs in.
        |> Enum.reject(&String.starts_with?(&1.path, "/admin/decisions"))

      assert length(routes) > 15

      for %{verb: verb, path: path} <- routes do
        conn = dispatch(build_conn(), @endpoint, verb, concrete(path), %{})

        assert redirected_to(conn) =~ sign_in(path),
               "#{verb |> to_string() |> String.upcase()} #{path} is reachable logged out"
      end
    end

    # The old Workflow paths redirect to the Workflow app for 30 days
    # (TalesForgeWeb.WorkflowRedirectController). The Workflow app signs in.
    test "the old Workflow paths redirect to the Workflow app, signed out too" do
      routes =
        TalesForgeWeb.Router
        |> Phoenix.Router.routes()
        |> Enum.filter(&(&1.plug == TalesForgeWeb.WorkflowRedirectController))

      assert length(routes) == 2 * length(TalesForge.Ops.Admin.AppRole.workflow_paths())

      for %{path: path} <- routes, verb <- [:get, :post] do
        conn = dispatch(build_conn(), @endpoint, verb, concrete(path), %{})
        assert conn.status == 307
        assert redirected_to(conn, 307) == "https://whyse-workflow.fly.dev" <> concrete(path)
      end
    end

    test "the public list is exactly what the router exposes" do
      routes = TalesForgeWeb.Router |> Phoenix.Router.routes() |> Enum.map(&{&1.verb, &1.path})
      for route <- @public, do: assert(route in routes)
    end

    test "LiveViews (game, character play, admin) can't be mounted" do
      for path <- ["/new/tin_valley", "/play/#{@id}"] do
        assert {:error, {:redirect, %{to: "/sign-in" <> _}}} = live(build_conn(), path)
      end

      for path <- ["/admin", "/admin/operate/costs"] do
        assert {:error, {:redirect, %{to: "/admin/login" <> _}}} = live(build_conn(), path)
      end
    end

    test "/ is the front door: 200, the pitch, no session names, nothing written" do
      {:ok, _session} =
        Sessions.create_session(%{name: "Secret Gate", adventure_id: "tin_valley"})

      sessions = Repo.aggregate(TalesForge.Game.Schemas.GameSession, :count)
      jobs = Repo.aggregate(Oban.Job, :count)

      html = build_conn() |> get(~p"/") |> html_response(200)
      assert html =~ "A fantasy world that keeps moving while you decide."
      assert html =~ "The plot isn't fixed."
      assert html =~ "Built with Grok"
      assert html =~ "Merovingia"
      assert html =~ ~r/<title[^>]*>Tales Forge<\/title>/
      refute html =~ "Tales Forge · Tales Forge"
      refute html =~ "Drawn by Grok"
      refute html =~ "Every portrait is painted by Grok"
      refute html =~ "Secret Gate"
      refute html =~ "Your tales"
      refute html =~ "Your first character is free"

      {:ok, view, _html} = live(build_conn(), ~p"/")
      assert has_element?(view, ~s(a#front-sign-in[href="/sign-in"]))
      assert has_element?(view, ~s(a#begin-top[href="/sign-in?return_to=%2Fnew%2Ftin_valley"]))

      # The quick start event does nothing for a visitor.
      render_hook(view, "new_session", %{"adventure" => "tin_valley"})

      assert Repo.aggregate(TalesForge.Game.Schemas.GameSession, :count) == sessions
      assert Repo.aggregate(Oban.Job, :count) == jobs
    end

    test "the sign-in card renders at /sign-in and /admin/login" do
      for path <- ["/sign-in", "/admin/login"] do
        html = build_conn() |> get(path) |> html_response(200)
        assert html =~ "<h1>Sign in</h1>"
        assert html =~ "Back to the front door"
        refute html =~ "admin-shell"
      end
    end

    # A websocket mount doesn't go through the router plugs: the LiveViews
    # themselves (and the live_session hooks) must refuse.
    test "a LiveView mounted without the router plugs still refuses" do
      assert {:error, {:redirect, %{to: "/sign-in" <> _}}} =
               live_isolated(build_conn(), TalesForgeWeb.PlayLive, session: %{})

      assert {:error, {:redirect, %{to: "/admin/login" <> _}}} =
               live_isolated(build_conn(), TalesForgeWeb.AdminLive.CostsLive, session: %{})

      socket = %Socket{endpoint: @endpoint}

      assert {:halt, %Socket{redirected: {:redirect, %{to: "/admin/login" <> _}}}} =
               Hooks.on_mount(:require_team_member, %{}, %{}, socket)

      assert {:halt, _} = TalesForgeWeb.LiveAuth.on_mount(:default, %{}, %{}, socket)
    end

    test "opening a game doesn't queue its opening scene (no AI call)" do
      Oban.Testing.with_testing_mode(:manual, fn ->
        {:ok, session} = Sessions.create_session(%{name: "Gate", adventure_id: "tin_valley"})
        jobs_before = Repo.aggregate(Oban.Job, :count)

        assert build_conn() |> get(~p"/play/#{session.id}") |> redirected_to() =~
                 ~r{^/sign-in(\?|$)}

        assert {:error, {:redirect, _}} = live(build_conn(), ~p"/play/#{session.id}")

        assert Repo.aggregate(Oban.Job, :count) == jobs_before
      end)
    end

    test "the login page and its assets render" do
      html = build_conn() |> get(~p"/sign-in") |> html_response(200)
      assert html =~ "Sign in"

      for asset <- ["/favicon.ico", "/robots.txt"] do
        assert build_conn() |> get(asset) |> response(200)
      end
    end
  end

  test "the Fly health check answers 200 logged out, without a session cookie" do
    conn = get(build_conn(), ~p"/health")

    assert response(conn, 200) == "ok"
    refute Map.has_key?(conn.resp_cookies, "_ex_tales_forge_key")
  end

  test "fly.toml and fly.playtest.toml point the health check at /health" do
    for file <- ["fly.toml", "fly.playtest.toml"] do
      assert File.read!(file) =~ ~s(path = "/health"), "#{file} health check path"
    end
  end

  test "production deploys blue-green and stops gracefully (fly.toml)" do
    toml = File.read!("fly.toml")
    assert toml =~ ~s(strategy = "bluegreen")
    assert toml =~ ~s(kill_signal = "SIGTERM")
    assert toml =~ ~s(kill_timeout = "30s")
    # Blue-green needs a health check on the service.
    assert toml =~ ~s(path = "/health")
  end

  describe "magic-link sign-in is gone" do
    test "its routes answer 404" do
      conn = post(build_conn(), "/admin/login", %{"email" => "founder@example.com"})
      assert response(conn, 404)
      assert build_conn() |> get("/admin/magic/some-token") |> response(404)
    end
  end

  describe "a signed-in GitHub user who isn't on the team" do
    test "is refused everywhere, and gets the front door at /" do
      conn = log_in_non_member(build_conn())

      for path <- ["/play/#{@id}", "/admin", "/admin/code-docs/"] do
        assert conn |> get(path) |> redirected_to() =~ sign_in(path)
      end

      html = conn |> get("/") |> html_response(200)
      assert html =~ "A fantasy world that keeps moving while you decide."
      refute html =~ "Your tales"
    end
  end

  describe "a team member" do
    setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

    test "gets the player and admin pages with no second admin step", %{conn: conn} do
      html = conn |> get("/") |> html_response(200)
      assert html =~ ~s(id="new-tin_valley")
      refute html =~ "Some faces from Merovingia"
      assert conn |> get("/admin") |> html_response(200)
      assert conn |> get("/admin/operate/costs") |> html_response(200)
      assert {:ok, _view, _html} = live(conn, "/admin/operate/telemetry/home")
    end

    test "is sent on from the sign-in card", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, "/sign-in")
      assert {:error, {:live_redirect, %{to: "/admin"}}} = live(conn, "/admin/login")
    end

    test "signs out to the front door, and a reload shows it", %{conn: conn} do
      conn = get(conn, "/")
      conn = conn |> recycle() |> delete(~p"/admin/logout")
      assert redirected_to(conn) == "/"

      html = conn |> recycle() |> get("/") |> html_response(200)
      assert html =~ "A fantasy world that keeps moving while you decide."
      refute html =~ ~s(id="new-tin_valley")
    end
  end
end
