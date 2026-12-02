defmodule TalesForge.AppRole do
  @moduledoc """
  Which app this is (production, playtest or local) and which app owns what.

  Each thing lives in one place: founder surveys and the frozen team
  presentation (`/admin/team/presentation`) live on this app, the idea board
  on `/team` lives on Workflow (decision 2026-10-10, admin split; presentation
  moved back 2026-12-02), the founders' decisions and docs live on Workflow,
  and playtest runs only on playtest. The other app redirects those admin pages
  (`TalesForgeWeb.Plugs.HomeApp`), links to
  them from the admin nav, and refuses to store that data
  (`TalesForge.Surveys.save_section/3`, `TalesForge.Config.playtest_runner?/0`).

  The role comes from the app name (`FLY_APP_NAME`, set by Fly; config
  `:app_name`, `app_name/0`): a name containing
  "playtest" is playtest, any other name is production, and no name (dev, test)
  is `:local`, where everything is available. The other app's base URL is
  config `TalesForge.AppRole` (`:production_url`, `:playtest_url`).
  """

  alias TalesForge.AdminPaths

  @typedoc "This app's role."
  @type role :: :production | :playtest | :local

  @typedoc "Data that lives on exactly one app."
  @type area :: :surveys | :playtest_runs | :board | :collab

  @default_production_url "https://tales-forge.fly.dev"
  @default_playtest_url "https://tales-forge-playtest.fly.dev"
  @default_workflow_url "https://whyse-workflow.fly.dev"

  # The paths that Workflow (whyse-workflow) serves. The product app
  # redirects them there for 30 days (TalesForgeWeb.WorkflowRedirectController).
  @workflow_paths ~w(/team /admin/founders/decisions /admin/docs /admin/docs-files
                     /internal/board /internal/chat /internal/images /internal/work-log
                     /internal/workflow
                     /webhooks/github)

  @doc "This app's name (Fly's FLY_APP_NAME), or \"local\" off Fly."
  @spec app_name() :: String.t()
  def app_name do
    case Application.get_env(:ex_tales_forge, :app_name) do
      name when is_binary(name) and name != "" -> name
      _ -> "local"
    end
  end

  @doc """
  True for the playtest app (its name contains "playtest").

      iex> TalesForge.AppRole.playtest?("tales-forge-playtest")
      true
      iex> TalesForge.AppRole.playtest?(nil)
      false
  """
  @spec playtest?(term()) :: boolean()
  def playtest?(app) when is_binary(app), do: String.contains?(app, "playtest")
  def playtest?(_app), do: false

  @doc """
  The shared bearer token of the machine-to-machine `/internal/*` endpoints
  between the apps (the Fly secret `COSTS_PEER_TOKEN`, config `:costs_peer`),
  or nil when unset or blank (then those endpoints are off). Lives here, in
  shared code, because the signed-out endpoints check it
  (`TalesForgeWeb.PeerToken`); admin modules only read it.
  """
  @spec peer_token() :: String.t() | nil
  def peer_token do
    with token when is_binary(token) <-
           Application.get_env(:ex_tales_forge, :costs_peer, [])[:token],
         trimmed when trimmed != "" <- String.trim(token) do
      trimmed
    else
      _ -> nil
    end
  end

  @doc """
  This app's role, from its app name.

      iex> TalesForge.AppRole.role("tales-forge-playtest")
      :playtest
      iex> TalesForge.AppRole.role("tales-forge")
      :production
      iex> TalesForge.AppRole.role("local")
      :local
  """
  @spec role(String.t()) :: role()
  def role(app \\ app_name()) do
    cond do
      app == "local" -> :local
      playtest?(app) -> :playtest
      true -> :production
    end
  end

  @doc """
  The app that owns `area`: surveys live on production and playtest runs on
  playtest. The idea board (`:board`, `/team`) and the founders' decisions
  and docs (`:collab`) live on Workflow, its own app (board card "Workflow
  split 5/5"). The frozen presentation is on this app, not in those areas.

      iex> TalesForge.AppRole.home(:surveys)
      :production
      iex> TalesForge.AppRole.home(:playtest_runs)
      :playtest
      iex> TalesForge.AppRole.home(:board)
      :workflow
      iex> TalesForge.AppRole.home(:collab)
      :workflow
  """
  @spec home(area()) :: :production | :playtest | :workflow
  def home(:surveys), do: :production
  def home(:board), do: :workflow
  def home(:collab), do: :workflow
  def home(:playtest_runs), do: :playtest

  @doc """
  True when `area`'s data lives on this app. On `:local`, every product-app
  area is here; the Workflow areas never are.
  """
  @spec here?(area(), role()) :: boolean()
  def here?(area, role \\ role()) do
    case home(area) do
      :workflow -> false
      home -> role == :local or role == home
    end
  end

  @doc "The paths that Workflow serves; the product app redirects them there."
  @spec workflow_paths() :: [String.t()]
  def workflow_paths, do: @workflow_paths

  @doc """
  The area an admin path belongs to, or nil: `/admin/founders/survey`,
  `/admin/founders/surveys` and below are `:surveys`; `/admin/play/runs` and
  below are `:playtest_runs`; `/team` (the idea board) is `:board`, but
  `/team/presentation` is not (it redirects to the frozen deck on this app);
  `/admin/founders/decisions`, `/admin/docs` and `/admin/docs-files` and below
  are `:collab`. Their old paths (`/admin/survey`, `/admin/surveys`,
  `/admin/playtest`; `TalesForge.AdminPaths`) count too.

      iex> TalesForge.AppRole.area_for_path("/admin/surveys/founder-survey-3/results.csv")
      :surveys
      iex> TalesForge.AppRole.area_for_path("/admin/playtest/abc")
      :playtest_runs
      iex> TalesForge.AppRole.area_for_path("/admin/founders/survey")
      :surveys
      iex> TalesForge.AppRole.area_for_path("/admin/play/runs/abc")
      :playtest_runs
      iex> TalesForge.AppRole.area_for_path("/team")
      :board
      iex> TalesForge.AppRole.area_for_path("/team/presentation")
      nil
      iex> TalesForge.AppRole.area_for_path("/admin/team/presentation")
      nil
      iex> TalesForge.AppRole.area_for_path("/admin/founders/decisions/some-slug")
      :collab
      iex> TalesForge.AppRole.area_for_path("/admin/docs/personas.md")
      :collab
      iex> TalesForge.AppRole.area_for_path("/admin/docs-files/images/a.png")
      :collab
      iex> TalesForge.AppRole.area_for_path("/admin/play/sessions")
      nil
  """
  @spec area_for_path(String.t()) :: area() | nil
  def area_for_path(path) when is_binary(path) do
    path |> AdminPaths.legacy() |> String.split("/", trim: true) |> area_for_segments()
  end

  # One clause per area (and an explicit opt-out for the frozen presentation,
  # which used to be lumped in with `/team`).
  defp area_for_segments(["admin", "survey" | _]), do: :surveys
  defp area_for_segments(["admin", "surveys" | _]), do: :surveys
  defp area_for_segments(["admin", "playtest" | _]), do: :playtest_runs
  defp area_for_segments(["admin", "decisions" | _]), do: :collab
  defp area_for_segments(["admin", "docs" | _]), do: :collab
  defp area_for_segments(["admin", "docs-files" | _]), do: :collab
  defp area_for_segments(["team", "presentation" | _]), do: nil
  defp area_for_segments(["team" | _]), do: :board
  defp area_for_segments(_path), do: nil

  @doc """
  Where a request for `path` (with an optional `query`) should go instead: the
  same page on the app that owns it, or nil when it is served here. The URL uses
  the page's old path (`TalesForge.AdminPaths.legacy/1`), which every version
  of the other app understands.

      iex> TalesForge.AppRole.redirect_url("/admin/play/runs/abc", "x=1", :production)
      "https://tales-forge-playtest.fly.dev/admin/playtest/abc?x=1"
      iex> TalesForge.AppRole.redirect_url("/admin/play/runs/abc", nil, :playtest)
      nil
  """
  @spec redirect_url(String.t(), String.t() | nil, role()) :: String.t() | nil
  def redirect_url(path, query \\ nil, role \\ role()) do
    case area_for_path(path) do
      nil ->
        nil

      area ->
        if here?(area, role), do: nil, else: url(home(area), target_path(area, path), query)
    end
  end

  @doc """
  Link to `path` for `area`: the path itself when the area lives here, else
  the full URL on the app that owns it, with the page's old path (see
  `redirect_url/3`).

      iex> TalesForge.AppRole.link(:surveys, "/admin/founders/survey", :playtest)
      "https://tales-forge.fly.dev/admin/survey"
      iex> TalesForge.AppRole.link(:surveys, "/admin/founders/survey", :production)
      "/admin/founders/survey"
  """
  @spec link(area(), String.t(), role()) :: String.t()
  def link(area, path, role \\ role()) do
    if here?(area, role), do: path, else: url(home(area), target_path(area, path), nil)
  end

  # Workflow knows only the current paths; the product apps also know the old
  # admin paths (TalesForge.AdminPaths.legacy/1), so links between them use those.
  defp target_path(area, path) do
    if home(area) == :workflow,
      do: AdminPaths.canonical(path),
      else: AdminPaths.legacy(path)
  end

  @doc "Base URL of the production, playtest or Workflow app (config `TalesForge.AppRole`)."
  @spec base_url(:production | :playtest | :workflow) :: String.t()
  def base_url(:production), do: config_url(:production_url, @default_production_url)
  def base_url(:playtest), do: config_url(:playtest_url, @default_playtest_url)
  def base_url(:workflow), do: config_url(:workflow_url, @default_workflow_url)

  @doc """
  Display name of the app that owns `area`, e.g. for a notice or nav label.

      iex> TalesForge.AppRole.home_label(:board)
      "Workflow"
      iex> TalesForge.AppRole.home_label(:playtest_runs)
      "playtest"
  """
  @spec home_label(area()) :: String.t()
  def home_label(area) do
    case home(area) do
      :production -> "production"
      :playtest -> "playtest"
      :workflow -> "Workflow"
    end
  end

  @doc """
  `path` with a query string appended when one is present.

      iex> TalesForge.AppRole.with_query("/admin/team/presentation", "x=1")
      "/admin/team/presentation?x=1"
      iex> TalesForge.AppRole.with_query("/admin/team/presentation", "")
      "/admin/team/presentation"
      iex> TalesForge.AppRole.with_query("/admin/team/presentation", nil)
      "/admin/team/presentation"
  """
  @spec with_query(String.t(), String.t() | nil) :: String.t()
  def with_query(path, query) when query in [nil, ""], do: path
  def with_query(path, query), do: path <> "?" <> query

  defp url(app, path, query) do
    base = app |> base_url() |> String.trim_trailing("/")
    with_query(base <> path, query)
  end

  defp config_url(key, default) do
    case Application.get_env(:ex_tales_forge, __MODULE__, []) |> Keyword.get(key) do
      url when is_binary(url) and url != "" -> url
      _ -> default
    end
  end
end
