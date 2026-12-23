defmodule TalesForgeWeb.HomeComponents do
  @moduledoc """
  The signed-in Choose a World shelf (`TalesForgeWeb.HomeLive`): header,
  returning-player bookmark ribbon and world folio cards. Styles are in
  `assets/css/home.css`.
  """
  use TalesForgeWeb, :html

  attr :flash, :map, required: true
  attr :admin_email, :string, default: nil, doc: "set for a team member"
  attr :player, :string, required: true
  attr :worlds, :list, required: true, doc: "list of `{world, tale_count}` tuples"
  attr :latest_tale, :map, default: nil, doc: "resumable tale for the bookmark ribbon"

  @doc """
  The signed-in Choose a World page: dark manuscript room, header with brand,
  player, Admin (team members only) and Sign out, optional bookmark ribbon,
  and two-up world folio cards.
  """
  @spec home_page(map()) :: Phoenix.LiveView.Rendered.t()
  def home_page(assigns) do
    ~H"""
    <div class="ui-manuscript ms-home">
      <header class="ms-home-bar">
        <.link navigate={~p"/"} class="ms-home-brand">
          <span class="ms-home-mono" aria-hidden="true">TF</span> Tales Forge
        </.link>
        <div class="ms-home-bar-end">
          <span class="ms-home-who">{@player}</span>
          <.link :if={@admin_email} href={~p"/admin"} class="ms-home-link">Admin</.link>
          <.link href={~p"/admin/logout"} method="delete" class="ms-home-link ms-home-signout">
            Sign out
          </.link>
        </div>
      </header>

      <main class="ms-home-main">
        <.resume_ribbon :if={@latest_tale} tale={@latest_tale} />

        <div class="ms-home-title">
          <h1>Choose a World</h1>
          <p>Pick a setting to explore its tales.</p>
          <div class="ms-home-rule" aria-hidden="true"></div>
        </div>

        <div class="ms-home-grid">
          <.world_folio
            :for={{world, tale_count} <- @worlds}
            world={world}
            tale_count={tale_count}
          />
        </div>
      </main>

      <Layouts.flash_group flash={@flash} />
    </div>
    """
  end

  attr :tale, :map, required: true

  @doc "Returning-player bookmark ribbon for the most recent resumable tale."
  @spec resume_ribbon(map()) :: Phoenix.LiveView.Rendered.t()
  def resume_ribbon(assigns) do
    ~H"""
    <div id="resume-ribbon" class="ms-home-ribbon">
      <span class="ms-home-ribbon-lbl">Continue your tale</span>
      <span class="ms-home-ribbon-t">
        <b>{@tale.name || "Unnamed hero"}</b> — <i>{@tale.adventure_title}</i>
      </span>
      <.link navigate={tale_path(@tale)} id="resume-tale" class="ms-home-btn">
        Resume →
      </.link>
    </div>
    """
  end

  attr :world, :map, required: true
  attr :tale_count, :integer, required: true

  @doc "One world folio card on the Choose a World shelf."
  @spec world_folio(map()) :: Phoenix.LiveView.Rendered.t()
  def world_folio(%{world: %{status: :playable}} = assigns) do
    ~H"""
    <article id={"world-#{@world.id}"} class="ms-home-folio" data-status="playable">
      <div class="ms-home-plate">
        <img
          :if={@world.cover_image}
          src={@world.cover_image}
          alt={@world.name}
          class="ms-home-plate-img"
        />
      </div>
      <div class="ms-home-folio-body">
        <div class="ms-home-eyebrow">{@world.tag}</div>
        <h2>{@world.name}</h2>
        <div class="ms-home-sub">{@world.subtitle}</div>
        <p class="ms-home-blurb">{@world.blurb}</p>
        <div class="ms-home-foot">
          <span>{tale_count_label(@tale_count)}</span>
          <.link
            navigate={~p"/worlds/#{@world.id}"}
            id={"enter-#{@world.id}"}
            class="ms-home-btn"
          >
            {@world.cta_label} →
          </.link>
        </div>
      </div>
    </article>
    """
  end

  def world_folio(assigns) do
    ~H"""
    <article
      id={"world-#{@world.id}"}
      class="ms-home-folio ms-home-folio-soon"
      data-status="coming_soon"
    >
      <div class="ms-home-plate">
        <.coming_soon_art art={@world.cover_art} />
        <div :if={@world.badge_label} class="ms-home-seal">
          <span>{@world.badge_label}</span>
        </div>
      </div>
      <div class="ms-home-folio-body">
        <div class="ms-home-eyebrow ms-home-eyebrow-soon">{@world.tag}</div>
        <h2 class="ms-home-h2-soon">{@world.name}</h2>
        <div class="ms-home-sub">{@world.subtitle}</div>
        <p class="ms-home-blurb ms-home-blurb-soon">{@world.blurb}</p>
        <div class="ms-home-foot">
          <span class="ms-home-soon-lbl">{@world.coming_soon_label}</span>
          <span></span>
        </div>
      </div>
    </article>
    """
  end

  attr :art, :string, default: nil

  defp coming_soon_art(%{art: "london_1888_gaslamp"} = assigns) do
    ~H"""
    <div class="ms-home-muted">
      <svg
        viewBox="0 0 400 230"
        preserveAspectRatio="xMidYMid slice"
        class="ms-home-plate-svg"
        aria-hidden="true"
      >
        <defs>
          <linearGradient id="london-sky" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" stop-color="#2a2f3f" />
            <stop offset=".55" stop-color="#5b4a4a" />
            <stop offset="1" stop-color="#8a6a52" />
          </linearGradient>
          <radialGradient id="london-halo">
            <stop offset="0" stop-color="#ffe2a0" stop-opacity=".95" />
            <stop offset=".25" stop-color="#f0b860" stop-opacity=".5" />
            <stop offset="1" stop-color="#f0b860" stop-opacity="0" />
          </radialGradient>
          <linearGradient id="london-fog" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" stop-color="#b8a894" stop-opacity="0" />
            <stop offset="1" stop-color="#cbbca6" stop-opacity=".7" />
          </linearGradient>
        </defs>
        <rect width="400" height="230" fill="url(#london-sky)" />
        <path
          d="M0 150 L30 150 L30 120 L38 120 L38 110 L44 110 L44 120 L70 120 L70 135 L95 135 L95 100 L100 100 L104 40 L108 100 L113 100 L113 135 L140 135 L140 118 L150 118 L150 108 L156 108 L156 118 L180 118 L180 140 L400 140 L400 230 L0 230Z"
          fill="#3a3540"
          opacity=".75"
        />
        <path
          d="M200 230 L200 120 L215 120 L215 105 L222 105 L222 120 L250 120 L250 95 L262 95 L262 80 L268 62 L274 80 L274 95 L286 95 L286 125 L310 125 L310 108 L318 108 L318 125 L345 125 L345 112 L352 112 L352 125 L400 125 L400 230Z"
          fill="#1b1a22"
        />
        <rect x="0" y="130" width="400" height="100" fill="url(#london-fog)" />
        <circle cx="120" cy="128" r="70" fill="url(#london-halo)" />
        <rect x="118" y="132" width="4" height="98" fill="#141218" />
        <path d="M111 116 h18 l-3 16 h-12z" fill="#141218" />
        <rect x="114" y="119" width="12" height="11" fill="#ffd98a" />
        <rect x="0" y="175" width="400" height="55" fill="#d6c7ae" opacity=".35" />
        <path d="M150 230 l6 -40 h8 l4 40z" fill="#141218" opacity=".85" />
        <circle cx="160" cy="185" r="5" fill="#141218" opacity=".85" />
      </svg>
    </div>
    """
  end

  defp coming_soon_art(assigns), do: ~H""

  defp tale_count_label(1), do: "1 tale available"
  defp tale_count_label(n), do: "#{n} tales available"

  defp tale_path(%{kind: :session, id: id}), do: ~p"/play/#{id}"
  defp tale_path(%{kind: :draft, adventure_id: adv, id: id}), do: ~p"/new/#{adv}/#{id}"
end
