defmodule TalesForgeWeb.ConnCase do
  @moduledoc """
  This module defines the test case to be used by
  tests that require setting up a connection.

  Such tests rely on `Phoenix.ConnTest` and also
  import other functionality to make it easier
  to build common data structures and query the data layer.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use TalesForgeWeb.ConnCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      # The default endpoint for testing
      @endpoint TalesForgeWeb.Endpoint

      use TalesForgeWeb, :verified_routes

      # Import conveniences for testing with connections
      import Plug.Conn
      import Phoenix.ConnTest
      import TalesForgeWeb.ConnCase
      import TalesForge.DataCase, only: [save_session!: 1, put_stored_world!: 3]
    end
  end

  setup tags do
    TalesForge.DataCase.setup_sandbox(tags)
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end

  @doc """
  Signs the conn in as a GitHub team member, the app's only kind of user: puts
  the email and GitHub login in the session and caches an active membership of
  the test team (config/test.exs ADMIN_GITHUB_TEAM) for that login, so no
  GitHub call is made. Options: `:login` (default "tf-tester").
  """
  def log_in_admin(conn, email \\ "founder@example.com", opts \\ []) do
    login = Keyword.get(opts, :login, "tf-tester")
    put_team_membership(login, true)

    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session(TalesForge.Accounts.AdminAuth.session_key(), String.downcase(email))
    |> Plug.Conn.put_session(TalesForge.Accounts.AdminAuth.github_login_key(), login)
  end

  @doc """
  Signs the conn in as a GitHub user who is NOT an active team member (a valid
  looking session that must be refused everywhere).
  """
  def log_in_non_member(conn, login \\ "outsider") do
    put_team_membership(login, false)

    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session(TalesForge.Accounts.AdminAuth.session_key(), "#{login}@example.com")
    |> Plug.Conn.put_session(TalesForge.Accounts.AdminAuth.github_login_key(), login)
  end

  @doc "Caches `login`'s membership of the configured test team as `member?`."
  def put_team_membership(login, member?) do
    {org, slug} = TalesForge.Accounts.AdminAuth.GitHub.team()

    TalesForge.Accounts.AdminAuth.MembershipCache.put(
      {String.downcase(org), String.downcase(slug), String.downcase(login)},
      member?,
      :timer.hours(1)
    )
  end

  @doc """
  Clicks "Begin the tale" and waits for the live redirect to `/play`.

  The first click often starts the fill-on-begin task. An empty fill saves
  `filled_at`, which `push_patch`es the draft URL, and only then begins.
  `assert_redirect/1` treats that patch as a failed redirect, or times out
  at 100ms before the async task has finished. This waits for the redirect
  itself, and ignores patches in between.
  """
  @spec begin_the_tale(%Phoenix.LiveViewTest.View{}) :: String.t()
  def begin_the_tale(view) do
    view |> Phoenix.LiveViewTest.element("#creation-begin") |> Phoenix.LiveViewTest.render_click()
    {path, _flash} = await_play(view)
    path
  end

  @doc "Waits for a live redirect, skipping `push_patch` messages. See `begin_the_tale/1`."
  @spec await_play(%Phoenix.LiveViewTest.View{}, timeout()) :: {String.t(), map()}
  def await_play(view, timeout \\ 2_000) do
    %{proxy: {ref, topic, _}, endpoint: endpoint} = view
    deadline = System.monotonic_time(:millisecond) + timeout
    await_play_redirect(ref, topic, endpoint, view, deadline)
  end

  defp await_play_redirect(ref, topic, endpoint, view, deadline) do
    remain = deadline - System.monotonic_time(:millisecond)

    receive do
      {^ref, {:patch, ^topic, _opts}} ->
        await_play_redirect(ref, topic, endpoint, view, deadline)

      {^ref, {:redirect, ^topic, %{to: path} = opts}} ->
        {path, Phoenix.LiveView.Utils.verify_flash(endpoint, opts[:flash])}
    after
      max(remain, 0) ->
        raise ArgumentError,
              "expected #{inspect(view.module)} to redirect to /play, but got none"
    end
  end
end
