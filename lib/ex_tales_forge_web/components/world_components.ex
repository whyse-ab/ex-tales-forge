defmodule TalesForgeWeb.WorldComponents do
  @moduledoc """
  The world frontispiece (`TalesForgeWeb.WorldLive`): header with back link
  and centered parchment folio with banner art, intro, pills, how-it-plays
  rule box, and tales grid. Styles are in `assets/css/home.css`.
  """
  use TalesForgeWeb, :html

  attr :flash, :map, required: true
  attr :world, :map, required: true
  attr :adventures, :list, required: true

  @doc "The world frontispiece page."
  @spec world_page(map()) :: Phoenix.LiveView.Rendered.t()
  def world_page(assigns) do
    ~H"""
    <div class="ui-manuscript ms-home">
      <header class="ms-home-bar">
        <.link navigate={~p"/"} class="ms-home-brand">
          <span class="ms-home-mono" aria-hidden="true">TF</span> Tales Forge
        </.link>
        <.link navigate={~p"/"} id="back-to-worlds" class="ms-home-back">
          ← All Worlds
        </.link>
      </header>

      <main class="ms-home-main">
        <div class="ms-world-front">
          <div :if={@world.banner_image} class="ms-world-pano">
            <img src={@world.banner_image} alt={@world.name} class="ms-world-pano-img" />
          </div>

          <div class="ms-home-eyebrow ms-world-eyebrow">{@world.eyebrow}</div>
          <h1>{@world.name}</h1>
          <div class="ms-world-epi">{@world.subtitle}</div>
          <p :for={para <- intro_paragraphs(@world.intro)} class="ms-world-intro">{para}</p>

          <div :if={@world.pills != []} class="ms-world-pills">
            <span :for={pill <- @world.pills}>{pill}</span>
          </div>

          <div :if={@world.how_it_plays != ""} class="ms-world-how">
            <b>{@world.how_it_plays_label}</b>{@world.how_it_plays}
          </div>

          <div class="ms-world-sec">{@world.tales_heading}</div>

          <div class="ms-world-adv">
            <article
              :for={adventure <- @adventures}
              id={"adventure-#{adventure.id}"}
              class="ms-world-card"
            >
              <div class="ms-world-card-th">
                <img
                  :if={adventure.card_image}
                  src={adventure.card_image}
                  alt={adventure.title}
                  class="ms-world-card-img"
                />
              </div>
              <h3>{adventure.title}</h3>
              <p>{adventure.blurb}</p>
              <.link
                navigate={~p"/new/#{adventure.id}"}
                id={"begin-#{adventure.id}"}
                class="ms-home-btn"
              >
                Begin the tale
              </.link>
            </article>

            <div
              :if={@world.placeholder_title != ""}
              id="more-tales-placeholder"
              class="ms-world-ph"
            >
              <h3>{@world.placeholder_title}</h3>
              <p>{@world.placeholder_body}</p>
            </div>
          </div>
        </div>
      </main>

      <Layouts.flash_group flash={@flash} />
    </div>
    """
  end

  # The intro may hold several paragraphs, separated by a blank line.
  defp intro_paragraphs(intro), do: String.split(intro, ~r/\n\s*\n/, trim: true)
end
