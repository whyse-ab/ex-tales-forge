defmodule TalesForgeWeb.LegalLive do
  @moduledoc """
  The public `/privacy` and `/terms` pages, in the manuscript skin. The X
  developer app links to them.

  PLACEHOLDER(copy): the text is a PLACEHOLDER. Case writes the copy, and Fredrik
  agrees to it before this ships.
  """

  use TalesForgeWeb, :public_live_view

  @impl true
  def mount(_params, _session, socket) do
    title = if socket.assigns.live_action == :privacy, do: "Privacy", else: "Terms"
    {:ok, assign(socket, page_title: title, title: title)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="ui-manuscript ms-signin">
      <main id={"legal-#{@live_action}"} class="ms-signin-card ms-legal">
        <a href={~p"/"} class="ms-signin-brand">Tales Forge</a>
        <h1>{@title}</h1>
        <p id="legal-placeholder" class="ms-legal-draft">
          PLACEHOLDER. This is a draft. The final text comes soon.
        </p>
        <.privacy :if={@live_action == :privacy} />
        <.terms :if={@live_action == :terms} />
        <a href={~p"/"} class="ms-signin-back">Back to the front door</a>
      </main>
    </div>
    """
  end

  # PLACEHOLDER(copy): draft text until Case's copy, agreed by Fredrik.
  defp privacy(assigns) do
    ~H"""
    <h2>What we keep</h2>
    <p>
      When you sign in with X, we keep your X user id, your handle, your display name and the domain of your email address. We do not keep your email address, and we do not keep your X password or tokens.
    </p>
    <p>We keep the characters and the tales you play, so you can come back to them.</p>
    <h2>Why</h2>
    <p>We use these to let you sign in, to keep your tales yours, and to run the game.</p>
    <h2>Removal</h2>
    <p>
      To remove your data, send a message to the Tales Forge account on X, or open an issue on GitHub.
    </p>
    """
  end

  # PLACEHOLDER(copy): draft text until Case's copy, agreed by Fredrik.
  defp terms(assigns) do
    ~H"""
    <h2>The game</h2>
    <p>
      Tales Forge is a hobby project in early play. The game master is an AI, and the tales it tells are fiction.
    </p>
    <h2>Fair play</h2>
    <p>Play for fun, and keep the table friendly. The team can close an account that harms others.</p>
    <h2>Changes</h2>
    <p>The game changes often. These terms can change too, and this page shows the current text.</p>
    """
  end
end
