defmodule TalesForgeWeb.TeamPresentationController do
  @moduledoc """
  The frozen founders' presentation: `GET /admin/team/presentation` and its
  assets, team members only, and `GET /team/presentation`, which redirects
  here (query kept) so old bookmarks still work.

  The HTML, CSS and images live in `priv/static/team-presentation` (see that
  folder's README). They are not in `TalesForgeWeb.static_paths/0`, so the
  public `Plug.Static` never serves them. The page is a snapshot of
  `WhyseFlowWeb.TeamPresentationLive`, frozen at the 10 Oct 2026 `game.json`
  numbers, with no JavaScript and no board data.
  """

  use TalesForgeWeb, :controller

  @legacy_to "/admin/team/presentation"
  @allowed_ext ~w(.html .css .jpg .jpeg .webp .png .svg .ico)

  @doc """
  Redirects `/team/presentation` to `/admin/team/presentation`, keeping the
  query string. No sign-in on this hop: the admin page does its own.
  """
  @spec legacy(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def legacy(conn, _params) do
    redirect(conn, to: with_query(@legacy_to, conn.query_string))
  end

  @doc """
  Serves the snapshot's `index.html`, or one of its assets. Paths that try to
  leave the folder, a missing file, a symlink, or a type we do not serve
  (for example the README) get 404.
  """
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, params) do
    relative =
      case params do
        %{"path" => [_ | _] = segments} -> Path.join(segments)
        _missing_or_empty -> "index.html"
      end

    case Path.safe_relative(relative) do
      {:ok, rel} -> serve(conn, rel)
      :error -> not_found(conn)
    end
  end

  @doc """
  The folder the snapshot is served from: the `:team_presentation_dir` app
  setting when set (tests), otherwise `priv/static/team-presentation` of the
  running app.
  """
  @spec snapshot_dir() :: Path.t()
  def snapshot_dir do
    Application.get_env(:ex_tales_forge, :team_presentation_dir) ||
      Application.app_dir(:ex_tales_forge, "priv/static/team-presentation")
  end

  defp serve(conn, relative) do
    path = Path.join(snapshot_dir(), relative)

    with true <- Path.extname(path) in @allowed_ext,
         {:ok, %{type: :regular}} <- File.lstat(path) do
      conn
      |> put_resp_content_type(type_for(path), nil)
      |> put_resp_header("cache-control", "private, max-age=300")
      |> send_file(200, path)
    else
      _missing_or_not_a_file -> not_found(conn)
    end
  end

  defp type_for(file) do
    case Path.extname(file) do
      ".html" -> "text/html"
      ext -> MIME.from_path("file#{ext}")
    end
  end

  defp not_found(conn),
    do: conn |> put_resp_content_type("text/plain") |> send_resp(404, "Not Found")

  defp with_query(path, query) when query in [nil, ""], do: path
  defp with_query(path, query), do: path <> "?" <> query
end
