defmodule TalesForgeWeb.TeamPresentationControllerTest do
  @moduledoc false
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  @index "/admin/team/presentation"
  @css "/admin/team/presentation/assets/css/app.css"
  @hero "/admin/team/presentation/images/team/hero-480.webp"

  describe "admin" do
    setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

    test "signed in, the page is the frozen deck", %{conn: conn} do
      conn = get(conn, @index)
      assert html_response(conn, 200) =~ "How Tales Forge gets built"
      assert conn.resp_body =~ ~s(href="/admin/team/presentation/assets/css/app.css")
      assert conn.resp_body =~ "/admin/team/presentation/images/team/hero-960"
      refute conn.resp_body =~ " /images/team/"
      refute conn.resp_body =~ "present-start"
      assert get_resp_header(conn, "cache-control") == ["private, max-age=300"]
    end

    test "a snapshot asset is served behind auth", %{conn: conn} do
      css = get(conn, @css)
      assert response(css, 200)
      assert get_resp_header(css, "content-type") == ["text/css"]
      assert get_resp_header(css, "cache-control") == ["private, max-age=300"]

      hero = get(conn, @hero)
      assert response(hero, 200)
      assert [type] = get_resp_header(hero, "content-type")
      assert type =~ "webp" or type =~ "image/"
    end

    test "the README and missing files are 404", %{conn: conn} do
      assert response(get(conn, @index <> "/README.md"), 404)
      assert response(get(conn, @index <> "/nope.html"), 404)
    end

    test "paths that leave the snapshot folder are 404", %{conn: conn} do
      assert response(get(conn, @index <> "/../favicon.ico"), 404)
      assert response(get(conn, @index <> "/%2E%2E/favicon.ico"), 404)
      assert response(get(conn, @index <> "/assets/..%2F..%2Ffavicon.ico"), 404)
    end

    test "linked from the admin nav as a full page load", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/admin/operate/costs")
      link = element(view, ~s(#admin-nav a[href="#{@index}"]), "Presentation")
      assert render(link) =~ ~s(href="#{@index}")
      refute render(link) =~ "data-phx-link"
    end
  end

  test "anonymous and non-team users are redirected to login, page and assets" do
    for conn <- [build_conn(), log_in_non_member(build_conn())],
        path <- [@index, @index <> "/", @css, @hero] do
      assert redirected_to(get(conn, path)) =~ "/admin/login"
    end
  end

  test "/team/presentation redirects to the admin page, query kept, signed in or not" do
    for conn <- [build_conn(), log_in_admin(build_conn())] do
      assert redirected_to(get(conn, "/team/presentation"), 302) == @index
      assert redirected_to(get(conn, "/team/presentation?x=1"), 302) == @index <> "?x=1"
    end
  end

  test "not served by the public static path" do
    assert response(get(build_conn(), "/team-presentation/index.html"), 404)
    refute "team-presentation" in TalesForgeWeb.static_paths()
  end

  test "the snapshot files have no debug markup, badge, flash, or board links" do
    dir = Application.app_dir(:ex_tales_forge, "priv/static/team-presentation")

    files =
      dir
      |> Path.join("**/*")
      |> Path.wildcard()
      |> Enum.filter(
        &(File.regular?(&1) and Path.extname(&1) in ~w(.html .css .md .svg .js .txt))
      )

    assert files != []

    for path <- files do
      body = File.read!(path)
      refute body =~ "@caller", path
      refute body =~ "data-phx-loc", path
      refute body =~ "LOCAL", path
      refute body =~ "Attempting to reconnect", path
      refute body =~ ~s(href="/team), path
      refute body =~ "Public presentation", path
    end
  end

  test "a symlink in the snapshot folder is 404, a regular file is served" do
    tmp = Path.join(System.tmp_dir!(), "team-pres-#{System.unique_integer([:positive])}")
    File.mkdir_p!(tmp)

    target =
      Path.join(System.tmp_dir!(), "team-pres-secret-#{System.unique_integer([:positive])}.html")

    File.write!(target, "SECRET_SHOULD_NOT_BE_SERVED")
    File.ln_s!(target, Path.join(tmp, "index.html"))
    File.write!(Path.join(tmp, "ok.html"), "<p>plain</p>")

    previous = Application.get_env(:ex_tales_forge, :team_presentation_dir)
    Application.put_env(:ex_tales_forge, :team_presentation_dir, tmp)

    on_exit(fn ->
      if previous do
        Application.put_env(:ex_tales_forge, :team_presentation_dir, previous)
      else
        Application.delete_env(:ex_tales_forge, :team_presentation_dir)
      end

      File.rm_rf!(tmp)
      File.rm(target)
    end)

    conn = log_in_admin(build_conn())
    denied = get(conn, @index)
    assert response(denied, 404)
    refute denied.resp_body =~ "SECRET_SHOULD_NOT_BE_SERVED"

    ok = get(log_in_admin(build_conn()), @index <> "/ok.html")
    assert response(ok, 200)
    assert ok.resp_body =~ "plain"
  end
end
