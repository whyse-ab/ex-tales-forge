defmodule TalesForgeWeb.AppComponents do
  @moduledoc """
  Components that show which app you are on (admin split, docs/decisions.md
  2026-10-10). There is no switch to the other app (decision 0084).

  - `env_badge/1`: a pill with this app's role (PRODUCTION, PLAYTEST or
    LOCAL) and the short commit it runs. The admin top bar shows it.
  - `lives_on/1`: "<what> lives on playtest ↗", a link to a one-home page
    (`TalesForge.Ops.Admin.AppRole` area) on the app that owns it.

  The role comes from `TalesForge.Ops.Admin.AppRole.role/1`; tests can pass `role`.
  """

  use Phoenix.Component

  alias TalesForge.Ops
  alias TalesForge.Ops.Admin.AppRole

  @doc """
  The environment badge. `role` defaults to this app's role; `sha` to the
  commit it runs (`GIT_SHA`), shown as 7 characters when known.

  The badge is a label, with the app name and commit as its tooltip.
  """
  attr :id, :string, default: "env-badge"
  attr :role, :atom, default: nil
  attr :sha, :string, default: nil

  attr :class, :string, default: nil

  @spec env_badge(map()) :: Phoenix.LiveView.Rendered.t()
  def env_badge(assigns) do
    role = assigns.role || AppRole.role()
    short = short_sha(assigns.sha || Ops.git_sha())

    assigns =
      assign(assigns,
        role: role,
        short: short,
        name: role_name(role),
        title: badge_title(role, AppRole.app_name(), short)
      )

    ~H"""
    <span
      id={@id}
      data-role={@role}
      title={@title}
      class={["inline-flex max-w-full items-center", @class]}
    >
      <.pill role={@role} name={@name} short={@short} />
    </span>
    """
  end

  attr :role, :atom, required: true
  attr :name, :string, required: true
  attr :short, :string, default: nil

  defp pill(assigns) do
    ~H"""
    <span class={[
      "inline-flex max-w-full items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-xs font-bold tracking-wide",
      role_class(@role)
    ]}>
      <span class="size-2 shrink-0 rounded-full bg-current" aria-hidden="true"></span>
      <span>{@name}</span>
      <span
        :if={@short}
        class="font-mono font-normal opacity-80"
      >
        {@short}
      </span>
    </span>
    """
  end

  @doc """
  The badge's tooltip: the role, the app name and the commit.

      iex> TalesForgeWeb.AppComponents.badge_title(:production, "tales-forge", "abcdef1")
      "You are on production (tales-forge, commit abcdef1)"
      iex> TalesForgeWeb.AppComponents.badge_title(:playtest, "tales-forge-playtest", nil)
      "You are on playtest (tales-forge-playtest)"
  """
  @spec badge_title(AppRole.role(), String.t(), String.t() | nil) :: String.t()
  def badge_title(role, app, short),
    do: "You are on #{role} (#{app}#{short && ", commit " <> short})"

  defp short_sha(sha) when is_binary(sha), do: String.slice(sha, 0, 7)
  defp short_sha(_sha), do: nil

  @doc """
  A link to a page that lives on one app only. Shows nothing when that page
  lives here. Example: "The idea board lives on production ↗".
  """
  attr :id, :string, default: nil
  attr :area, :atom, required: true
  attr :path, :string, required: true
  attr :what, :string, required: true
  attr :role, :atom, default: nil

  @spec lives_on(map()) :: Phoenix.LiveView.Rendered.t()
  def lives_on(assigns) do
    role = assigns.role || AppRole.role()

    assigns =
      assign(assigns,
        here?: AppRole.here?(assigns.area, role),
        href: AppRole.link(assigns.area, assigns.path, role),
        home: AppRole.home_label(assigns.area)
      )

    ~H"""
    <a
      :if={not @here?}
      id={@id}
      href={@href}
      data-cross-app
      class="inline-flex min-h-11 items-center gap-1 font-semibold text-[var(--paper-accent)] underline"
    >
      {@what} lives on {@home} ↗
    </a>
    """
  end

  @doc """
  The display name of a role.

      iex> TalesForgeWeb.AppComponents.role_name(:playtest)
      "PLAYTEST"
  """
  @spec role_name(AppRole.role()) :: String.t()
  def role_name(:production), do: "PRODUCTION"
  def role_name(:playtest), do: "PLAYTEST"
  def role_name(_local), do: "LOCAL"

  defp role_class(:production), do: "border-red-800 bg-red-700 text-white"
  defp role_class(:playtest), do: "border-amber-700 bg-amber-300 text-amber-950"
  defp role_class(_local), do: "border-slate-500 bg-slate-200 text-slate-900"
end
