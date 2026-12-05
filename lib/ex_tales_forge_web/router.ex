defmodule TalesForgeWeb.Router do
  @moduledoc """
  Routes. `/` is public: the front door for a visitor, the home for a signed-in
  team member. Everything else requires a signed-in member of the
  ADMIN_GITHUB_TEAM GitHub team (`TalesForge.AdminAuth`): the play pages (the character creation
  screen at /new/:adventure, a game), the admin area (with LiveDashboard at
  /admin/oban, the ExDoc code docs at /admin/code-docs and the frozen team
  presentation at /admin/team/presentation) and anything added later under the
  `:browser` pipeline. Any team member gets the admin pages; there is no
  separate admin login. `/team/presentation` redirects to that admin page.

  The play pages (`/new/*`, `/play/:id`) also let in an admitted X player or
  a reviewer with the access code (`TalesForge.PlayerAuth`, the `:player`
  pipeline); a player opens only their own sessions.

  The only public routes are `/`, the sign-in card (`/sign-in` for players,
  `/admin/login` for the admin pages), the GitHub and X OAuth
  request/callback, the reviewer code form, the waitlist page, `/privacy`,
  `/terms`, logout, the Fly health check (`/health`), the web app manifest
  (`/manifest.webmanifest`), the `/team/presentation` redirect (the admin page
  then does the sign-in) and the token-guarded machine-to-machine
  `/internal/costs`, `/internal/version` and `/internal/product/*`. The Workflow paths
  (`TalesForge.AppRole.workflow_paths/0`) redirect to the Workflow app for 30 days. Static assets are served by the endpoint before the router.
  """

  use TalesForgeWeb, :router

  alias TalesForgeWeb.AdminLive.Hooks
  alias TalesForgeWeb.Plugs.HomeApp
  alias TalesForgeWeb.Plugs.RequirePlayer
  alias TalesForgeWeb.Plugs.RequireTeamMember

  # HTML basics, no sign-in required. Only for `/`, the sign-in and OAuth routes below.
  pipeline :public_browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {TalesForgeWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  # The default for every page: pages that live on the other app (surveys on
  # production, playtest runs on playtest; TalesForge.AppRole) redirect there,
  # then a signed-in GitHub team member, otherwise a redirect to the sign-in
  # card (/admin/login for /admin/*, /sign-in for the rest). LiveViews are also checked on mount (the
  # live_sessions below plus `TalesForgeWeb.LiveAuth` in every `:live_view`), so
  # a websocket connect can't skip this plug.
  pipeline :browser do
    plug :public_browser
    plug HomeApp
    plug RequireTeamMember
  end

  # The play pages: like :browser, but an admitted X player or a reviewer may
  # also come in (TalesForge.PlayerAuth).
  pipeline :player do
    plug :public_browser
    plug HomeApp
    plug RequirePlayer
  end

  # LiveDashboard: keep the query on the bare URL, add the admin breadcrumbs.
  pipeline :telemetry do
    plug TalesForgeWeb.Plugs.TelemetryChrome
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  # Fly health check (fly.toml / fly.playtest.toml). No session, no pipeline.
  get "/health", TalesForgeWeb.HealthController, :show

  # The installable app's manifest (TalesForgeWeb.WebAppController). Public, so
  # the browser can read it without a session; icons and /sw.js are static.
  get "/manifest.webmanifest", TalesForgeWeb.WebAppController, :manifest

  # The front door (signed out) or the home (signed in), and the sign-in card.
  # Signed out, `/` reads nothing from the database and calls no AI.
  scope "/", TalesForgeWeb do
    pipe_through :public_browser

    live_session :front,
      on_mount: [{TalesForgeWeb.AssignPageTitle, :compose}, {Hooks, :maybe_team_member}] do
      live "/", HomeLive, :index
      live "/sign-in", SignInLive, :index
      live "/admin/login", SignInLive, :admin
      live "/waitlist", WaitlistLive, :index
      live "/privacy", LegalLive, :privacy
      live "/terms", LegalLive, :terms
    end

    get "/auth/x", PlayerAuthController, :x_request
    get "/auth/x/callback", PlayerAuthController, :x_callback
    post "/sign-in/reviewer", PlayerAuthController, :reviewer
  end

  scope "/admin", TalesForgeWeb do
    pipe_through :public_browser

    get "/auth/github", AdminGithubAuthController, :request
    get "/auth/github/callback", AdminGithubAuthController, :callback
    delete "/logout", AdminSessionController, :delete
  end

  scope "/", TalesForgeWeb do
    pipe_through :player

    # The play LiveViews check the viewer themselves (TalesForgeWeb.PlayerGate).
    live_session :play,
      on_mount: [{TalesForgeWeb.AssignPageTitle, :compose}, {Hooks, :maybe_team_member}] do
      live "/new/:adventure", CreationLive, :new
      live "/new/:adventure/:draft_id", CreationLive, :draft
      live "/play/:id", PlayLive, :show
    end
  end

  # The admin area, grouped by purpose (decision 2026-10-10; the nav and the
  # home's cards come from TalesForgeWeb.AdminSections): Founders, Play and
  # test, Operate, Develop and Docs.
  scope "/admin", TalesForgeWeb.AdminLive do
    pipe_through :browser

    live_session :admin,
      on_mount: [{TalesForgeWeb.AssignPageTitle, :compose}, {Hooks, :require_team_member}] do
      live "/", DashboardLive, :index
      # Play and test
      live "/play/sessions", SessionLive.Index, :index
      live "/play/sessions/:id", SessionLive.Show, :show
      live "/play/sessions/:id/characters", CharacterLive.Index, :index
      live "/play/sessions/:id/characters/:character_id", CharacterLive.Show, :show
      live "/play/sessions/:id/turns", TurnLive.Index, :index
      live "/play/players", PlayersLive, :index
      # Founders: session versus canon (a review per session, on a button)
      live "/founders/canon-review", CanonReviewLive.Index, :index
      live "/founders/canon-review/:id", CanonReviewLive.Show, :show
      # Operate
      live "/operate/costs", CostsLive, :index
      live "/operate/code-heat", CodeHeatLive, :index
    end

    # Pages that live on one app only (TalesForge.AppRole): playtest runs on
    # playtest; surveys, decisions and docs on production. Their own live_sessions, so navigating to
    # them is a full page load through the :browser pipeline, where HomeApp
    # sends them to the other app when they don't live here.
    live_session :admin_playtest,
      on_mount: [{TalesForgeWeb.AssignPageTitle, :compose}, {Hooks, :require_team_member}] do
      live "/play/runs", PlaytestLive.Index, :index
      live "/play/runs/:id", PlaytestLive.Show, :show
    end

    live_session :admin_surveys,
      on_mount: [{TalesForgeWeb.AssignPageTitle, :compose}, {Hooks, :require_team_member}] do
      live "/founders/survey", SurveyLive.Show, :current
      live "/founders/surveys", SurveyLive.Index, :index
      live "/founders/surveys/:id", SurveyLive.Show, :show
      live "/founders/surveys/:id/results", SurveyLive.Results, :index
    end
  end

  scope "/admin" do
    pipe_through [:browser, :telemetry]

    import Phoenix.LiveDashboard.Router

    # Operate: telemetry (LiveDashboard: metrics, processes, Oban, Ecto).
    live_dashboard "/operate/telemetry",
      metrics: TalesForgeWeb.Telemetry,
      home_app: {"Tales Forge", :ex_tales_forge},
      # The way back is the breadcrumb bar (TalesForgeWeb.Plugs.TelemetryChrome).
      # A dashboard menu entry can only link to a dashboard page, so it can't
      # point at /admin#section-operate itself.
      on_mount: [TalesForgeWeb.LiveAuth]
  end

  # The old admin URLs (before the 2026-10-10 regrouping) and everything below
  # them redirect to where the page lives now (TalesForge.AdminPaths), query
  # kept. Behind the sign-in like every admin page; on the wrong app, HomeApp
  # sends the old path across first.
  scope "/admin", TalesForgeWeb do
    pipe_through :browser

    # The section roots (/admin/play, ...) have no page of their own: they
    # open that section on the admin home.
    for {segment, _anchor} <- TalesForge.AdminPaths.section_roots() do
      get "/#{segment}", AdminRedirectController, :section
    end

    for old <- TalesForge.AdminPaths.old_segments() do
      get "/#{old}", AdminRedirectController, :show
      get "/#{old}/*rest", AdminRedirectController, :show
    end
  end

  # ExDoc site built into the release (CodeDocsController) and the images of
  # the docs viewer. Every page and asset needs a signed-in team member, like
  # the rest of the app.
  scope "/admin", TalesForgeWeb do
    pipe_through :browser

    get "/code-docs/*path", CodeDocsController, :show

    # Frozen founders' presentation (TeamPresentationController). Not in
    # static_paths; every page and asset needs a signed-in team member.
    get "/team/presentation", TeamPresentationController, :show
    get "/team/presentation/*path", TeamPresentationController, :show

    # Founder survey result downloads (team members only, like every page).
    get "/founders/surveys/:id/results.csv", SurveyExportController, :csv
    get "/founders/surveys/:id/results.md", SurveyExportController, :markdown
  end

  # Machine-to-machine: production's costs page reads playtest's aggregated
  # playtest-run AI spend. Answers on the playtest app only, and only while
  # COSTS_PEER_TOKEN is set (404 otherwise); needs it as a bearer token (401);
  # see CostsPeerController. /internal/version (both apps, same token) gives the
  # running commit; see VersionPeerController. /internal/online (playtest only,
  # same token) gives production's header the founders online on playtest; see
  # OnlinePeerController. None of them calls an LLM.
  scope "/internal", TalesForgeWeb do
    pipe_through :api

    get "/costs", CostsPeerController, :show
    get "/version", VersionPeerController, :show
    get "/online", OnlinePeerController, :show
  end

  # The product-app API that Workflow reads (costs, online, running commits;
  # PRODUCT_APP_API_TOKEN, 404 while unset); see ProductApiController. None of
  # them calls an LLM.
  scope "/internal/product", TalesForgeWeb do
    pipe_through :api

    get "/costs", ProductApiController, :costs
    get "/online", ProductApiController, :online
    get "/running-commits", ProductApiController, :running_commits
    get "/persona-scores", ProductApiController, :persona_scores
  end

  # Old bookmarks for the presentation; the admin page does the sign-in.
  # Declared before the Workflow catch-all, which would otherwise take
  # `/team/presentation` as `/team/*rest`.
  scope "/", TalesForgeWeb do
    get "/team/presentation", TeamPresentationController, :legacy
  end

  # Workflow moved to its own app (whyse-workflow, board card "Workflow split
  # 5/5"). For 30 days, its old URLs here redirect to the same path and query
  # there (307, so a POST stays a POST). Workflow does its own sign-in.
  # Remove this scope after the 30 days (docs/decisions.md). `/team` stays
  # here; `/team/presentation` is handled above.
  scope "/", TalesForgeWeb do
    for path <- TalesForge.AppRole.workflow_paths() do
      match :*, path, WorkflowRedirectController, :show
      match :*, path <> "/*rest", WorkflowRedirectController, :show
    end
  end

  # Swoosh mailbox preview in development (LiveDashboard lives at /admin/operate/telemetry)
  if Application.compile_env(:ex_tales_forge, :dev_routes) do
    scope "/dev" do
      pipe_through :browser

      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
