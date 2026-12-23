defmodule TalesForgeWeb.XSignInTest do
  use TalesForgeWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias TalesForge.Accounts.PlayerAuth
  alias TalesForge.Accounts.Players
  alias TalesForge.Accounts.Players.{Player, Profile}
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Tales.NotFound
  alias TalesForge.Repo

  @stub TalesForge.Accounts.PlayerAuth.X
  @callback_url TalesForgeWeb.Endpoint.url() <> "/auth/x/callback"
  @access_token "x-user-token"
  @refresh_token "x-refresh-token"
  @x_source_url "https://github.com/whyse-ab/ex-tales-forge/blob/main/lib/ex_tales_forge/accounts/player_auth/x.ex"
  @x_source_path "lib/ex_tales_forge/accounts/player_auth/x.ex"
  @x_note "We use X only to read your handle when you sign in, then hand the access back. We never read your posts or who you follow."

  setup do
    saved = Map.new([:x_oauth, :reviewer_access], &{&1, Application.get_env(:ex_tales_forge, &1)})

    on_exit(fn ->
      Enum.each(saved, fn {k, v} -> Application.put_env(:ex_tales_forge, k, v) end)
    end)

    Application.put_env(:ex_tales_forge, :x_oauth, client_id: "xid", client_secret: "xsecret")
    :ok
  end

  # The X API at the boundary: the token endpoint, GET /2/users/me, and revoke.
  defp stub_x(user, opts \\ []) do
    test = self()
    revoke = Keyword.get(opts, :revoke, :ok)

    Req.Test.stub(@stub, fn conn ->
      case {conn.method, conn.request_path} do
        {"POST", "/2/oauth2/token"} ->
          {:ok, body, conn} = Plug.Conn.read_body(conn)
          auth = conn |> Plug.Conn.get_req_header("authorization") |> List.first()
          send(test, {:token, URI.decode_query(body), auth})

          Req.Test.json(conn, %{
            "access_token" => @access_token,
            "refresh_token" => @refresh_token,
            "token_type" => "bearer"
          })

        {"GET", "/2/users/me"} ->
          send(test, {:me, URI.decode_query(conn.query_string)})
          Req.Test.json(conn, %{"data" => user})

        {"POST", "/2/oauth2/revoke"} ->
          {:ok, body, conn} = Plug.Conn.read_body(conn)
          auth = conn |> Plug.Conn.get_req_header("authorization") |> List.first()
          send(test, {:revoke, URI.decode_query(body), auth})

          case revoke do
            :ok ->
              Req.Test.json(conn, %{"revoked" => true})

            :error ->
              conn
              |> Plug.Conn.put_status(500)
              |> Req.Test.json(%{"error" => "server_error"})
          end
      end
    end)
  end

  defp refute_persisted_tokens(conn, log) do
    refute inspect(get_session(conn)) =~ @access_token
    refute inspect(get_session(conn)) =~ @refresh_token
    refute inspect(Repo.query!("SELECT * FROM players")) =~ @access_token
    refute inspect(Repo.query!("SELECT * FROM players")) =~ @refresh_token
    refute log =~ @access_token
    refute log =~ @refresh_token
  end

  defp x_user(id, username),
    do: %{
      "id" => id,
      "username" => username
    }

  # The OAuth round trip; returns {authorize params, conn after the callback}.
  defp sign_in_with_x(opts \\ []) do
    conn = get(build_conn(), ~p"/auth/x")

    %URI{host: "x.com", path: "/i/oauth2/authorize", query: query} =
      URI.parse(redirected_to(conn))

    params = URI.decode_query(query)
    callback = Keyword.get(opts, :callback, %{"code" => "abc", "state" => params["state"]})
    {params, conn |> recycle() |> get(~p"/auth/x/callback?#{callback}")}
  end

  defp capture_sign_in(opts \\ []) do
    parent = self()

    log =
      capture_log(fn ->
        send(parent, {:signed_in, sign_in_with_x(opts)})
      end)

    assert_received {:signed_in, {params, conn}}
    {params, conn, log}
  end

  defp player!(id, status) do
    {:ok, player} = Players.sign_in(%Profile{x_user_id: id, x_username: "p#{id}"})

    {:ok, player} =
      if status == "admitted", do: Players.approve(player.id, "t"), else: {:ok, player}

    player
  end

  defp log_in_player(conn, %Player{id: id}),
    do: conn |> init_test_session(%{}) |> put_session(PlayerAuth.player_key(), id)

  describe "the OAuth flow" do
    test "sends PKCE S256 and the scopes, and the callback sends the verifier" do
      stub_x(x_user("480345779", "fpahlen"))

      {params, conn, log} =
        capture_sign_in()

      assert params["scope"] == "tweet.read users.read"
      assert params["client_id"] == "xid"
      assert params["redirect_uri"] == @callback_url
      assert params["code_challenge_method"] == "S256"

      assert_received {:token, body, "Basic " <> basic}
      assert Base.decode64!(basic) == "xid:xsecret"
      assert body["code"] == "abc"

      assert params["code_challenge"] ==
               Base.url_encode64(:crypto.hash(:sha256, body["code_verifier"]), padding: false)

      assert_received {:me, me}
      assert me == %{"user.fields" => "username"}

      assert_received {:revoke, revoke_body, "Basic " <> revoke_basic}
      assert Base.decode64!(revoke_basic) == "xid:xsecret"
      assert revoke_body["token"] == @access_token
      assert revoke_body["token_type_hint"] == "access_token"

      assert redirected_to(conn) == "/"
      player = Repo.get_by!(Player, x_user_id: "480345779")
      assert player.status == "admitted"
      refute Map.has_key?(player, :confirmed_email_domain)
      assert get_session(conn, PlayerAuth.player_key()) == player.id
      refute_persisted_tokens(conn, log)
    end

    test "a failed revoke still signs the player in, and the warning has no token" do
      stub_x(x_user("480345779", "fpahlen"), revoke: :error)

      {_params, conn, log} = capture_sign_in()

      assert_received {:revoke, _body, _auth}
      assert redirected_to(conn) == "/"
      assert Repo.get_by!(Player, x_user_id: "480345779").status == "admitted"
      assert get_session(conn, PlayerAuth.player_key())
      assert log =~ "could not revoke the access token (HTTP 500)"
      refute_persisted_tokens(conn, log)
    end

    test "a wrong state is refused and lands on /sign-in" do
      stub_x(x_user("480345779", "fpahlen"))
      {_params, conn} = sign_in_with_x(callback: %{"code" => "abc", "state" => "forged"})

      assert redirected_to(conn) == "/sign-in"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "didn't complete"
      refute_received {:token, _, _}
      assert Repo.aggregate(Player, :count) == 0
    end

    test "a callback without a state in the session is refused" do
      conn = get(build_conn(), ~p"/auth/x/callback?#{[code: "abc", state: "s"]}")
      assert redirected_to(conn) == "/sign-in"
    end

    test "an OAuth error from X lands on /sign-in" do
      {params, conn} =
        sign_in_with_x(callback: %{"error" => "access_denied", "state" => "unused"})

      assert params["state"]
      assert redirected_to(conn) == "/sign-in"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Please try again"
    end

    test "a user that no rule matches goes to the waitlist page" do
      stub_x(x_user("777", "newcomer"))
      {_params, conn} = sign_in_with_x()

      assert redirected_to(conn) == "/waitlist"
      html = conn |> recycle() |> get(~p"/waitlist") |> html_response(200)
      assert html =~ "on the list"
      assert html =~ "@newcomer"

      # A waitlisted player opens no play page and no admin page.
      assert conn |> recycle() |> get(~p"/new/tin_valley") |> redirected_to() =~ "/sign-in"
      assert conn |> recycle() |> get(~p"/admin") |> redirected_to() =~ "/admin/login"
    end
  end

  describe "the sign-in card" do
    test "shows Sign in with X while the X keys are set, and hides it otherwise" do
      {:ok, view, html} = live(build_conn(), ~p"/sign-in?return_to=/new/tin_valley")
      assert has_element?(view, ~s(a#x-login[href="/auth/x?return_to=%2Fnew%2Ftin_valley"]))
      assert has_element?(view, "#x-login-note")
      assert html =~ @x_note
      assert html =~ "See the code"

      assert has_element?(
               view,
               ~s(#x-login-note a[href="#{@x_source_url}"][target="_blank"][rel="noopener"]),
               "See the code"
             )

      paths =
        Regex.scan(
          ~r{href="https://github.com/whyse-ab/ex-tales-forge/blob/main/([^"]+)"},
          html,
          capture: :all_but_first
        )
        |> List.flatten()

      assert @x_source_path in paths
      refute html =~ ~r{ex-tales-forge/blob/(?!main/)[^"/]+/lib/}

      for path <- paths do
        assert File.exists?(path), "#{path} is missing"
      end

      Application.put_env(:ex_tales_forge, :x_oauth, client_id: nil, client_secret: nil)
      {:ok, view, _html} = live(build_conn(), ~p"/sign-in")
      refute has_element?(view, "#x-login")
      refute has_element?(view, "#x-login-note")
      assert build_conn() |> get(~p"/auth/x") |> redirected_to() == "/sign-in"
    end

    test "the admin card shows GitHub only" do
      {:ok, view, _html} = live(build_conn(), ~p"/admin/login")
      refute has_element?(view, "#x-login")
    end
  end

  describe "an admitted player" do
    setup do
      player = player!("801", "admitted")
      {:ok, player: player, conn: log_in_player(build_conn(), player)}
    end

    test "the home lists only the player's own tales", %{conn: conn, player: player} do
      {:ok, mine} = Sessions.create_session(%{adventure_id: "tin_valley", owner: player.id})
      {:ok, team} = Sessions.create_session(%{adventure_id: "tin_valley"})
      {:ok, other} = Sessions.create_session(%{adventure_id: "tin_valley", owner: "someone"})

      {:ok, view, html} = live(conn, ~p"/")
      assert html =~ "@p801"
      assert has_element?(view, ~s(#resume-tale[href="/play/#{mine.id}"]))
      refute has_element?(view, ~s(#resume-tale[href="/play/#{team.id}"]))
      refute has_element?(view, ~s(#resume-tale[href="/play/#{other.id}"]))
      refute html =~ ~s(href="/admin")
    end

    test "/play/:id opens the player's own session and 404s another's", %{
      conn: conn,
      player: player
    } do
      {:ok, mine} = Sessions.create_session(%{adventure_id: "tin_valley", owner: player.id})
      {:ok, team} = Sessions.create_session(%{adventure_id: "tin_valley"})

      assert {:ok, _view, _html} = live(conn, ~p"/play/#{mine.id}")
      assert_error_sent 404, fn -> get(conn, ~p"/play/#{team.id}") end
      assert_raise NotFound, fn -> live(conn, ~p"/play/#{team.id}") end
    end

    test "the admin pages send the player to the admin sign-in", %{conn: conn} do
      assert conn |> get(~p"/admin") |> redirected_to() =~ "/admin/login"
      assert {:error, {:redirect, _}} = live(conn, ~p"/admin/play/players")
    end

    test "a signed-in player sees the Choose a World shelf and can enter Merovingia", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, ~p"/")
      assert has_element?(view, ~s(#enter-merovingia[href="/worlds/merovingia"]))
      assert {:ok, _world, _html} = live(conn, ~p"/worlds/merovingia")
    end

    test "a revoke ends the session at the next request", %{conn: conn, player: player} do
      {:ok, _} = Players.revoke(player.id)
      assert conn |> get(~p"/new/tin_valley") |> redirected_to() =~ "/sign-in"
    end
  end

  test "a team member opens every session" do
    {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley", owner: "someone"})
    assert {:ok, _view, _html} = live(log_in_admin(build_conn()), ~p"/play/#{session.id}")
  end

  test "the admin approves a waitlisted player with one click" do
    player = player!("901", "waitlisted")
    {:ok, view, _html} = live(log_in_admin(build_conn()), ~p"/admin/play/players")

    assert has_element?(view, "#players-waitlist #player-#{player.id}")
    view |> element("#approve-#{player.id}") |> render_click()

    assert Players.get_admitted(player.id).admitted_by == "founder@example.com"
    refute has_element?(view, "#players-waitlist #player-#{player.id}")
  end

  test "the admin deletes a player and everything tied to the player" do
    player = player!("902", "admitted")
    {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley", owner: player.id})
    {:ok, view, _html} = live(log_in_admin(build_conn()), ~p"/admin/play/players")

    view |> element("#delete-#{player.id}") |> render_click()

    assert Players.get(player.id) == nil
    assert Repo.get(TalesForge.Game.Schemas.GameSession, session.id) == nil
    refute has_element?(view, "#player-#{player.id}")
  end

  describe "the reviewer access code" do
    @reviewer_code "reviewer-access-code-ok"

    setup do
      Application.put_env(:ex_tales_forge, :reviewer_access,
        code: @reviewer_code,
        until: Date.to_iso8601(Date.add(Date.utc_today(), 1))
      )
    end

    test "the right code gives a reviewer session; a wrong one is refused" do
      conn = post(build_conn(), ~p"/sign-in/reviewer", %{"code" => "wrong"})
      assert redirected_to(conn) == "/sign-in"

      conn = post(build_conn(), ~p"/sign-in/reviewer", %{"code" => @reviewer_code})
      assert redirected_to(conn) == "/"
      assert conn |> recycle() |> get(~p"/") |> html_response(200) =~ "Reviewer"
      assert PlayerAuth.viewer(conn).owner =~ "reviewer:"
    end

    test "two reviewer logins cannot see each other's tales" do
      conn1 = post(build_conn(), ~p"/sign-in/reviewer", %{"code" => @reviewer_code})
      conn2 = post(build_conn(), ~p"/sign-in/reviewer", %{"code" => @reviewer_code})
      owner1 = PlayerAuth.viewer(conn1).owner
      owner2 = PlayerAuth.viewer(conn2).owner
      assert owner1 != owner2
      assert String.starts_with?(owner1, "reviewer:")
      assert String.starts_with?(owner2, "reviewer:")

      {:ok, tale} = Sessions.create_session(%{adventure_id: "tin_valley", owner: owner1})

      {:ok, view, _html} = live(recycle(conn1), ~p"/")
      assert has_element?(view, ~s(#resume-tale[href="/play/#{tale.id}"]))

      {:ok, view, _html} = live(recycle(conn2), ~p"/")
      refute has_element?(view, "#resume-ribbon")

      assert_error_sent 404, fn -> get(recycle(conn2), ~p"/play/#{tale.id}") end
      assert {:ok, _view, _html} = live(recycle(conn1), ~p"/play/#{tale.id}")
    end

    test "a past end date turns the login off and ends the session" do
      conn = post(build_conn(), ~p"/sign-in/reviewer", %{"code" => @reviewer_code})

      Application.put_env(:ex_tales_forge, :reviewer_access,
        code: @reviewer_code,
        until: Date.to_iso8601(Date.add(Date.utc_today(), -1))
      )

      assert conn |> recycle() |> get(~p"/new/tin_valley") |> redirected_to() =~ "/sign-in"
      refute TalesForge.Accounts.ReviewerAuth.enabled?()
    end

    test "request logs do not contain the reviewer code, OAuth code, state or verifier" do
      secret = "filter-check-#{System.unique_integer([:positive])}-s3cretValue"
      prev = Logger.level()

      log =
        capture_log(fn ->
          Logger.configure(level: :debug)

          try do
            post(build_conn(), ~p"/sign-in/reviewer", %{"code" => secret})

            get(
              build_conn(),
              ~p"/auth/x/callback?#{[code: secret, state: secret, code_verifier: secret]}"
            )
          after
            Logger.configure(level: prev)
          end
        end)

      refute log =~ secret

      filtered =
        Phoenix.Logger.filter_values(%{
          "code" => secret,
          "state" => secret,
          "code_verifier" => secret,
          "password" => secret,
          "access_token" => secret,
          "refresh_token" => secret,
          "other" => "ok"
        })

      assert filtered["other"] == "ok"
      assert filtered["code"] == "[FILTERED]"
      assert filtered["state"] == "[FILTERED]"
      assert filtered["code_verifier"] == "[FILTERED]"
      assert filtered["password"] == "[FILTERED]"
      assert filtered["access_token"] == "[FILTERED]"
      assert filtered["refresh_token"] == "[FILTERED]"
      refute inspect(filtered) =~ secret
    end
  end
end
