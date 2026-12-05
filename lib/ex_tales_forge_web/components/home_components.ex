defmodule TalesForgeWeb.HomeComponents do
  @moduledoc """
  The signed-in home (`TalesForgeWeb.HomeLive`): the page frame, the Tin Valley
  card and the "Your tales" list. Styles are in `assets/css/home.css`.
  """
  use TalesForgeWeb, :html

  alias TalesForge.Game.Adventures
  alias TalesForge.Tales.Tale
  alias TalesForgeWeb.AppComponents
  alias TalesForgeWeb.LastPlayed

  attr :flash, :map, required: true
  attr :admin_email, :string, default: nil, doc: "set for a team member"
  attr :player, :string, required: true
  attr :adventures, :list, required: true
  attr :tales, :list, required: true
  attr :now, DateTime, required: true
  attr :older, :boolean, required: true

  @doc """
  The whole page: the room, a header with the wordmark, the player and Sign
  out, and the card with "Your tales" (or the inn-door line for a new player).
  Only a team member (`admin_email`) sees the Admin link and the environment
  badge, and only in the header.
  """
  def home_page(assigns) do
    ~H"""
    <div class="ui-manuscript ms-home">
      <div class="ms-home-wrap">
        <header class="ms-home-bar">
          <.link navigate={~p"/"} class="ms-home-brand">Tales Forge</.link>
          <div class="ms-home-bar-end">
            <span class="ms-home-who">
              <span class="ms-home-seal" aria-hidden="true">{initial(@player)}</span>
              {@player}
            </span>
            <.link :if={@admin_email} href={~p"/admin"} class="ms-home-link">Admin</.link>
            <AppComponents.env_badge :if={@admin_email} switch_path={~p"/"} compact />
            <.link href={~p"/admin/logout"} method="delete" class="ms-home-link ms-home-signout">
              Sign out
            </.link>
          </div>
        </header>

        <main>
          <div class="ms-home-grid" data-empty={to_string(@tales == [])}>
            <div>
              <p :if={@tales != []} class="ms-home-pitch">
                A fantasy world that keeps moving while you decide.
              </p>
              <p :if={@tales == []} class="ms-home-welcome">
                You haven’t yet pushed through the inn door.
              </p>
              <.adventure_card :for={adventure <- @adventures} adventure={adventure} />
            </div>
            <.your_tales :if={@tales != []} tales={@tales} now={@now} older={@older} />
          </div>
        </main>
      </div>

      <Layouts.flash_group flash={@flash} />
    </div>
    """
  end

  attr :adventure, Adventures, required: true

  @doc "The card of an offered adventure: its map, blurb, Create a character, and a quick start."
  def adventure_card(assigns) do
    ~H"""
    <article id={"new-#{@adventure.id}"} class="ms-home-card">
      <img
        src={"/images/adventures/#{@adventure.id}.jpg"}
        alt={"Map of #{@adventure.title}"}
        width="1280"
        height="649"
      />
      <div class="ms-home-card-body">
        <h1>{@adventure.title}</h1>
        <p class="ms-home-blurb">{@adventure.blurb}</p>
        <.link
          navigate={~p"/new/#{@adventure.id}"}
          id={"create-#{@adventure.id}"}
          class="ms-home-create"
        >
          Create a character
        </.link>
        <button
          type="button"
          phx-click="new_session"
          phx-value-adventure={@adventure.id}
          id={"quick-#{@adventure.id}"}
          class="ms-home-quick"
        >
          or start at once as Elara Voss
        </button>
      </div>
    </article>
    """
  end

  attr :tales, :list, required: true
  attr :now, DateTime, required: true
  attr :older, :boolean, required: true

  @shown 5

  @doc "\"Your tales\": about five rows, then a link for the older ones."
  def your_tales(assigns) do
    assigns =
      assign(
        assigns,
        :rows,
        if(assigns.older, do: assigns.tales, else: Enum.take(assigns.tales, @shown))
      )

    ~H"""
    <section id="your-tales" class="ms-home-tales">
      <h2>Your tales</h2>
      <ul class="ms-home-list">
        <li :for={tale <- @rows}>
          <.link navigate={path(tale)} id={"tale-#{tale.id}"} class="ms-home-tale">
            <span class="ms-home-tale-seal" aria-hidden="true">
              <.quill :if={!tale.name} />
              <span :if={tale.name}>{initial(tale.name)}</span>
            </span>
            <span>
              <span class="ms-home-name" data-unnamed={to_string(!tale.name)}>
                {tale.name || "Unnamed hero"}
              </span>
              <span :if={!tale.name} class="ms-home-nudge">Name them when you return</span>
              <span class="ms-home-where">{tale.place}</span>
              <span class="ms-home-when">
                {LastPlayed.words(tale.updated_at, @now)} · {status_words(tale.status)}
              </span>
            </span>
            <span class="ms-home-chev" aria-hidden="true">›</span>
          </.link>
        </li>
      </ul>
      <button
        :if={!@older and length(@tales) > length(@rows)}
        type="button"
        phx-click="show_older"
        id="show-older"
        class="ms-home-older"
      >
        Show older tales
      </button>
    </section>
    """
  end

  defp quill(assigns) do
    ~H"""
    <svg viewBox="0 0 24 24" aria-hidden="true">
      <ellipse cx="14.8" cy="8.2" rx="8.2" ry="2.05" transform="rotate(-48 14.8 8.2)" />
      <path d="M9.6 12.2 5.4 21.6 6.7 21.8 10.6 13.2Z" />
    </svg>
    """
  end

  defp path(%Tale{kind: :session, id: id}), do: ~p"/play/#{id}"
  defp path(%Tale{kind: :draft, adventure_id: adventure, id: id}), do: ~p"/new/#{adventure}/#{id}"

  defp initial(name), do: name |> String.first() |> String.upcase()

  defp status_words(:unfinished), do: "Character not finished"
  defp status_words(:active), do: "In the middle of a scene"
  defp status_words(:paused), do: "Set aside"
  defp status_words(:ended), do: "Ended"
  defp status_words(:dead), do: "The character has died"
end
