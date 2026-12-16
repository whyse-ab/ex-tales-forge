defmodule TalesForgeWeb.LinkCrawlTest do
  @moduledoc """
  Link check for the signed-in app: seeds a session and a playtest run, then crawls from the player home and the admin dashboard, following
  every internal `href` and `src`, and asserts each one answers (no 404, no
  500, no redirect to the login page). Two pages per route are enough to cover
  every template; it runs in about a second and needs no network.

  Not followed: external links (checked by hand, GitHub repos may be private),
  `data-method` links (sign out is a DELETE), the LiveDashboard's own pages
  under `/admin/operate/telemetry/` and the built `/assets/*` (not built in CI: their
  folder must be one of `TalesForgeWeb.static_paths/0` instead).
  """
  use TalesForgeWeb.ConnCase, async: false

  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.{PlaytestRun, PlaytestScore}

  @per_route 2

  setup %{conn: conn} do
    on_exit(fn ->
      Application.delete_env(:ex_tales_forge, :code_docs_dir)
    end)

    dir = Path.join(System.tmp_dir!(), "crawl_code_docs_#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "index.html"), "<html><body>Code docs</body></html>")
    Application.put_env(:ex_tales_forge, :code_docs_dir, dir)

    on_exit(fn -> File.rm_rf!(dir) end)

    seed()
    {:ok, conn: log_in_admin(conn)}
  end

  test "every internal link on the signed-in pages resolves", %{conn: conn} do
    {visited, broken} = crawl(conn, ["/", "/admin"], %{}, [])

    assert broken == [], "broken links:\n" <> Enum.map_join(Enum.reverse(broken), "\n", & &1)

    # The crawl really reached the pages that carry the most links.
    for page <-
          ~w(/admin/play/runs /admin/play/sessions /admin/operate/costs) do
      assert Map.has_key?(visited, page), "crawl never reached #{page}"
    end

    assert Enum.any?(Map.keys(visited), &String.starts_with?(&1, "/admin/play/runs/"))
  end

  defp seed do
    {:ok, session} = Sessions.create_session(%{name: "Crawl", adventure_id: "tin_valley"})

    run =
      Repo.insert!(%PlaytestRun{
        game_session_id: session.id,
        persona: "paul",
        module: "tin_valley",
        build: "0.1.0",
        git_sha: "2a6589edcfcb2066731d951a7cd6c7fe45bdebd4",
        flags: %{"variant" => "default"},
        turn_limit: 2,
        turns_played: 1,
        status: "finished",
        stop_reason: "turn_limit",
        started_at: ~U[2026-10-07 17:38:00Z],
        finished_at: ~U[2026-10-07 17:40:00Z]
      })

    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 1,
      player_action: "I ask Brenna about the orcs.",
      narrative: "Brenna lowers her voice."
    })

    Repo.insert!(%PlaytestScore{
      playtest_run_id: run.id,
      kind: "session_affect",
      source: "jev",
      model: "jev",
      rubric_version: "paul-v2",
      overall: 4.1,
      scores: %{}
    })
  end

  defp crawl(_conn, [], visited, broken), do: {visited, broken}

  defp crawl(conn, [path | queue], visited, broken) do
    if Map.has_key?(visited, path) or route_full?(visited, path) do
      crawl(conn, queue, visited, broken)
    else
      {status, location, html} = fetch(conn, path)
      visited = Map.put(visited, path, status)

      broken =
        case check(status, location) do
          :ok -> broken
          {:error, why} -> ["#{path}: #{why}" | broken]
        end

      # Old admin URLs redirect to their new place: follow the redirect, so
      # the target is checked too.
      found =
        cond do
          html -> internal_links(path, html)
          internal_redirect?(location) -> [URI.parse(location).path]
          true -> []
        end

      crawl(conn, queue ++ found, visited, broken)
    end
  end

  defp fetch(conn, path) do
    conn = conn |> recycle() |> log_in_admin() |> get(path)
    location = conn |> get_resp_header("location") |> List.first()
    html? = conn |> get_resp_header("content-type") |> Enum.any?(&(&1 =~ "text/html"))
    {conn.status, location, if(conn.status == 200 and html?, do: conn.resp_body)}
  rescue
    # ConnTest re-raises what the app would render as a 404/500 page.
    error -> {"raised #{inspect(error.__struct__)}", nil, nil}
  end

  defp internal_redirect?("/" <> _ = location),
    do: not String.starts_with?(location, "/admin/login")

  defp internal_redirect?(_location), do: false

  defp check(200, _location), do: :ok

  defp check(status, location) when status in [301, 302, 307] do
    if location && String.starts_with?(location, "/admin/login"),
      do: {:error, "redirects to the login page"},
      else: :ok
  end

  defp check(status, _location), do: {:error, "#{status}"}

  defp internal_links(page, html) do
    doc = LazyHTML.from_document(html)

    links =
      (doc |> LazyHTML.query("a[href]:not([data-method])") |> LazyHTML.attribute("href")) ++
        (doc |> LazyHTML.query("[src]") |> LazyHTML.attribute("src")) ++
        (doc |> LazyHTML.query("link[href]") |> LazyHTML.attribute("href"))

    for link <- Enum.uniq(links),
        uri = URI.merge(URI.parse("http://app.test" <> page), link),
        uri.host == "app.test",
        path = uri.path,
        followed?(path),
        not old_workflow_link?(page, path),
        uniq: true,
        do: path
  end

  defp followed?("/assets/" <> _ = path) do
    [_, top | _] = String.split(path, "/")
    assert top in TalesForgeWeb.static_paths(), "#{path} is not under a static path"
    false
  end

  defp followed?("/admin/operate/telemetry/" <> _), do: false
  defp followed?(_path), do: true

  # The frozen presentation keeps its October links to the old Workflow pages.
  # These pages live on the Workflow app now (issue 963), so the crawl does
  # not follow them from the presentation.
  defp old_workflow_link?("/admin/team/presentation" <> _, path),
    do: String.starts_with?(path, ["/admin/founders/decisions", "/admin/docs"])

  defp old_workflow_link?(_page, _path), do: false

  # Pages with ids (/admin/play/sessions/<id>, /play/<id>...) are one template each.
  defp route_full?(visited, path) do
    pattern = route_pattern(path)

    pattern != path and
      Enum.count(Map.keys(visited), &(route_pattern(&1) == pattern)) >= @per_route
  end

  defp route_pattern(path),
    do:
      Regex.replace(~r/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/, path, ":id")
end
