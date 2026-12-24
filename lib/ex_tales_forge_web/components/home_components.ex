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
          <p>Step into a world and take up a tale.</p>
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
        <img
          :if={@world.cover_image}
          src={@world.cover_image}
          alt={@world.name}
          class="ms-home-plate-img"
        />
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

  defp tale_count_label(1), do: "1 tale available"
  defp tale_count_label(n), do: "#{n} tales available"

  defp tale_path(%{kind: :session, id: id}), do: ~p"/play/#{id}"
  defp tale_path(%{kind: :draft, adventure_id: adv, id: id}), do: ~p"/new/#{adv}/#{id}"
end
