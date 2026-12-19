defmodule TalesForge.Ops.Admin.AppRole do
  @moduledoc """
  Which app this is (production, playtest or local) and which app owns what.

  Each thing lives in one place: the frozen team presentation
  (`/admin/team/presentation`) lives on this app, the idea board on `/team`
  lives on Workflow (decision 2026-10-10, admin split; presentation moved
  back 2026-12-02), the founders' decisions and docs live on Workflow, and
  playtest runs only on playtest. The other app links to them
  (`TalesForgeWeb.AppComponents.lives_on/1`) and refuses to start a playtest run here (`TalesForge.Ops.Config.playtest_runner?/0`).

  The role comes from the app name (`FLY_APP_NAME`, set by Fly; config
  `:app_name`, `app_name/0`): a name containing
  "playtest" is playtest, any other name is production, and no name (dev, test)
  is `:local`, where everything is available. The other app's base URL is
  config `TalesForge.Ops.Admin.AppRole` (`:production_url`, `:playtest_url`).
  """

  @typedoc "This app's role."
  @type role :: :production | :playtest | :local

  @typedoc "Data that lives on exactly one app."
  @type area :: :playtest_runs | :board | :collab

  @default_production_url "https://tales-forge.fly.dev"
  @default_playtest_url "https://tales-forge-playtest.fly.dev"
  @default_workflow_url "https://whyse-workflow.fly.dev"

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

      iex> TalesForge.Ops.Admin.AppRole.playtest?("tales-forge-playtest")
      true
      iex> TalesForge.Ops.Admin.AppRole.playtest?(nil)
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
  def peer_token, do: TalesForge.Accounts.BearerToken.configured(:costs_peer)

  @doc """
  This app's role, from its app name.

      iex> TalesForge.Ops.Admin.AppRole.role("tales-forge-playtest")
      :playtest
      iex> TalesForge.Ops.Admin.AppRole.role("tales-forge")
      :production
      iex> TalesForge.Ops.Admin.AppRole.role("local")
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
  The app that owns `area`: playtest runs live on playtest. The idea board
  (`:board`, `/team`) and the founders' decisions and docs (`:collab`) live
  on Workflow, its own app (board card "Workflow split 5/5"). The frozen
  presentation is on this app, not in those areas.

      iex> TalesForge.Ops.Admin.AppRole.home(:playtest_runs)
      :playtest
      iex> TalesForge.Ops.Admin.AppRole.home(:board)
      :workflow
      iex> TalesForge.Ops.Admin.AppRole.home(:collab)
      :workflow
  """
  @spec home(area()) :: :playtest | :workflow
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

  @doc """
  Link to `path` for `area`: the path itself when the area lives here, else
  the full URL of the same path on the app that owns it.

      iex> TalesForge.Ops.Admin.AppRole.link(:playtest_runs, "/admin/play/runs", :production)
      "https://tales-forge-playtest.fly.dev/admin/play/runs"
      iex> TalesForge.Ops.Admin.AppRole.link(:playtest_runs, "/admin/play/runs", :playtest)
      "/admin/play/runs"
  """
  @spec link(area(), String.t(), role()) :: String.t()
  def link(area, path, role \\ role()) do
    if here?(area, role), do: path, else: String.trim_trailing(base_url(home(area)), "/") <> path
  end

  @doc "Base URL of the production, playtest or Workflow app (config `TalesForge.Ops.Admin.AppRole`)."
  @spec base_url(:production | :playtest | :workflow) :: String.t()
  def base_url(:production), do: config_url(:production_url, @default_production_url)
  def base_url(:playtest), do: config_url(:playtest_url, @default_playtest_url)
  def base_url(:workflow), do: config_url(:workflow_url, @default_workflow_url)

  @doc """
  Display name of the app that owns `area`, e.g. for a notice or nav label.

      iex> TalesForge.Ops.Admin.AppRole.home_label(:board)
      "Workflow"
      iex> TalesForge.Ops.Admin.AppRole.home_label(:playtest_runs)
      "playtest"
  """
  @spec home_label(area()) :: String.t()
  def home_label(area) do
    case home(area) do
      :playtest -> "playtest"
      :workflow -> "Workflow"
    end
  end

  defp config_url(key, default) do
    case Application.get_env(:ex_tales_forge, __MODULE__, []) |> Keyword.get(key) do
      url when is_binary(url) and url != "" -> url
      _ -> default
    end
  end
end
