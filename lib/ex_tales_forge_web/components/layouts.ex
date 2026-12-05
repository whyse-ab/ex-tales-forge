defmodule TalesForgeWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use TalesForgeWeb, :html

  alias TalesForgeWeb.AdminSections

  import TalesForgeWeb.AdminComponents

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  The head tags of the installable app (PWA): the web app manifest
  (`TalesForgeWeb.WebAppController`), the theme colour, the icons and the
  Home Screen title for iPhone, plus the registration of the install-only
  service worker (`priv/static/sw.js`). The name is "Tales Forge Playtest"
  on playtest.
  """
  @spec app_head(map()) :: Phoenix.LiveView.Rendered.t()
  def app_head(assigns) do
    assigns =
      assign(assigns,
        app_name: TalesForgeWeb.WebAppController.app_name(),
        theme_color: TalesForgeWeb.WebAppController.theme_color()
      )

    ~H"""
    <link rel="manifest" href="/manifest.webmanifest" />
    <meta name="theme-color" content={@theme_color} />
    <meta name="application-name" content={@app_name} />
    <meta name="mobile-web-app-capable" content="yes" />
    <meta name="apple-mobile-web-app-capable" content="yes" />
    <meta name="apple-mobile-web-app-status-bar-style" content="black-translucent" />
    <meta name="apple-mobile-web-app-title" content={@app_name} />
    <link rel="icon" href="/favicon.ico" sizes="any" />
    <link rel="icon" type="image/png" sizes="192x192" href="/app/icon-192.png" />
    <link rel="apple-touch-icon" sizes="180x180" href="/app/apple-touch-icon.png" />
    <script>
      if ("serviceWorker" in navigator) {
        window.addEventListener("load", () => navigator.serviceWorker.register("/sw.js"))
      }
    </script>
    """
  end

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :admin_email, :string,
    default: nil,
    doc:
      "the signed-in team member; only a team member sees the Admin link and the environment badge"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <div class="paper-home min-h-dvh">
      <header class="border-b border-[var(--paper-rule)] bg-[var(--paper-panel)] px-3 py-3 sm:px-6">
        <div class="mx-auto flex max-w-3xl items-center justify-between gap-4">
          <.link navigate={~p"/"} class="font-serif text-lg font-semibold text-[var(--paper-ink)]">
            Tales Forge
          </.link>
          <div class="flex flex-wrap items-center justify-end gap-x-3">
            <TalesForgeWeb.AppComponents.env_badge :if={@admin_email} switch_path={~p"/"} compact />
            <.link
              :if={@admin_email}
              href={~p"/admin"}
              class="text-sm text-[var(--paper-muted)] hover:text-[var(--paper-accent)] hover:underline"
            >
              Admin
            </.link>
            <.theme_toggle />
          </div>
        </div>
      </header>

      <main class="px-4 py-10 sm:px-6">
        <div class="mx-auto max-w-3xl space-y-4">
          {render_slot(@inner_block)}
        </div>
      </main>

      <.flash_group flash={@flash} />
    </div>
    """
  end

  attr :flash, :map, required: true

  slot :inner_block, required: true

  attr :active, :string, default: "dashboard"

  attr :page, :string,
    default: nil,
    doc: "the page's own name as the last breadcrumb, when it is more specific than its nav item"

  attr :other_app_path, :string,
    default: nil,
    doc:
      "for a page that both apps serve with their own data: its path, for \"Same page on <other app> ↗\" and the environment badge (other pages: the badge opens /admin)"

  attr :wide, :boolean,
    default: false,
    doc: "wider page (max-w-7xl) for pages with their own sidebar column, e.g. docs"

  attr :socket, :any,
    default: nil,
    doc:
      "the LiveView socket; with it, the header shows who is online (`TalesForgeWeb.OnlineHeaderLive`)"

  def admin(assigns) do
    ~H"""
    <%!-- .admin-shell opts the page into the theme toggle (paper palettes in app.css) --%>
    <div class="admin-shell paper-home min-h-dvh">
      <a
        id="skip-to-content"
        href="#admin-main"
        class="sr-only focus:not-sr-only focus:fixed focus:left-2 focus:top-2 focus:z-50 focus:rounded focus:bg-[var(--paper-panel)] focus:px-3 focus:py-2 focus:text-[var(--paper-ink)] focus:ring-2"
      >
        Skip to content
      </a>
      <header class="border-b border-[var(--paper-rule)] bg-[var(--paper-panel)] px-3 py-3 sm:px-6">
        <div class={["mx-auto flex items-center justify-between", admin_width(@wide)]}>
          <div>
            <p class="play-label text-[var(--paper-accent)]">Tales Forge</p>
            <h1 class="font-serif text-lg font-semibold text-[var(--paper-ink)]">Admin</h1>
          </div>
          <div class="flex flex-wrap items-center justify-end gap-2">
            {@socket &&
              live_render(@socket, TalesForgeWeb.OnlineHeaderLive,
                id: "admin-online",
                session: %{"id_prefix" => "admin-online"}
              )}
            <TalesForgeWeb.AppComponents.env_badge switch_path={@other_app_path} />
            <.theme_toggle />
          </div>
        </div>
      </header>

      <div class={[
        "mx-auto grid gap-4 px-3 py-4 sm:gap-6 sm:px-6 sm:py-8 lg:grid-cols-[12rem_minmax(0,1fr)]",
        admin_width(@wide)
      ]}>
        <%!-- Sticky on desktop so the nav column doesn't turn into blank space on long pages --%>
        <aside class="min-w-0 rounded-lg border border-[var(--paper-rule)] bg-[var(--paper-panel)] p-1.5 lg:sticky lg:top-4 lg:self-start lg:p-3">
          <.nav active={@active} />
        </aside>
        <main id="admin-main" tabindex="-1" class="min-w-0 space-y-4">
          <div class="flex flex-wrap items-center justify-between gap-x-4">
            <.admin_breadcrumbs active={@active} page={@page} />
            <TalesForgeWeb.AppComponents.other_app_link :if={@other_app_path} path={@other_app_path} />
          </div>
          {render_slot(@inner_block)}
        </main>
      </div>

      <.flash_group flash={@flash} />
    </div>
    """
  end

  @doc """
  The breadcrumbs above every admin page, Admin > Section > Page
  (`TalesForgeWeb.AdminSections.breadcrumbs/3`, from the regroup's section
  map). Wraps on a phone; the current page is marked `aria-current`.
  """
  attr :active, :string, default: "dashboard"
  attr :page, :string, default: nil

  @spec admin_breadcrumbs(map()) :: Phoenix.LiveView.Rendered.t()
  def admin_breadcrumbs(assigns) do
    assigns = assign(assigns, :crumbs, AdminSections.breadcrumbs(assigns.active, assigns.page))

    ~H"""
    <nav id="admin-breadcrumbs" aria-label="Breadcrumb">
      <ol class="flex flex-wrap items-center gap-x-1.5 gap-y-0.5 text-sm text-[var(--paper-muted)]">
        <li :for={{{label, href}, i} <- Enum.with_index(@crumbs)} class="flex items-center gap-1.5">
          <span :if={i > 0} aria-hidden="true">›</span>
          <.link
            :if={href}
            href={href}
            class="play-label text-[var(--paper-accent)] hover:underline"
          >
            {label}
          </.link>
          <span :if={!href} aria-current="page" class="play-label text-[var(--paper-ink)]">
            {label}
          </span>
        </li>
      </ol>
    </nav>
    """
  end

  defp admin_width(true), do: "max-w-7xl"
  defp admin_width(false), do: "max-w-6xl"

  @play_shell "play-shell flex h-dvh flex-col overflow-y-auto lg:overflow-hidden"

  @doc """
  The play page frame. The `ui-manuscript` class is the hook of the Living
  Manuscript skin (`assets/css/manuscript.css`).
  """
  attr :flash, :map, required: true
  slot :inner_block, required: true

  def play(assigns) do
    ~H"""
    <div class={"#{play_shell()} ui-manuscript"}>
      {render_slot(@inner_block)}
      <.flash_group flash={@flash} />
    </div>
    """
  end

  # The class string the play tests pin, plus the skin hook.
  defp play_shell, do: @play_shell

  @viewport "width=device-width, initial-scale=1"

  @doc """
  The content of the viewport meta of the root layout. On the play and
  creation pages (both on `play/1`) the layout extends under the notch and
  the home bar (`viewport-fit=cover`), which `manuscript.css` makes room for
  with `env(safe-area-inset-*)`. Other pages keep the usual string (the pages
  are recognised by their `live_module`). `assets/js/app.js` keeps the meta in step after live
  navigation by watching for the `.ui-manuscript` class.
  """
  @spec viewport_content(map()) :: String.t()
  def viewport_content(%{live_module: page})
      when page in [TalesForgeWeb.PlayLive, TalesForgeWeb.CreationLive],
      do: "#{@viewport}, viewport-fit=cover"

  def viewport_content(_assigns), do: @viewport

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} autohide />
      <.flash kind={:error} flash={@flash} />

      <%!-- Shown only if the socket is still down after a few seconds
           (assets/js/app.js). A deploy or a phone that wakes up reconnects
           in about 1 second, and then the user sees nothing. --%>
      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={JS.dispatch("tf:client-error-later", to: "#client-error")}
        data-show-js={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load. Each
  button is icon-only, so it carries an `aria-label` and a matching `title`
  ("System theme", "Light theme", "Dark theme").
  """
  @spec theme_toggle(map()) :: Phoenix.LiveView.Rendered.t()
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        type="button"
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
        aria-label="System theme"
        title="System theme"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        type="button"
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
        aria-label="Light theme"
        title="Light theme"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        type="button"
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
        aria-label="Dark theme"
        title="Dark theme"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
