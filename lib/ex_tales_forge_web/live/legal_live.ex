defmodule TalesForgeWeb.LegalLive do
  @moduledoc """
  The public `/privacy` and `/terms` pages, in the manuscript skin. The X
  developer app links to them. The text is the copy Fredrik agreed on
  2026-12-05 14:43, with tweaks agreed 15:24 (`docs/x-sign-in.md` lists what
  the code does for each promise). Change it only with his agreement.
  """

  use TalesForgeWeb, :public_live_view

  @impl true
  def mount(_params, _session, socket) do
    title = if socket.assigns.live_action == :privacy, do: "Privacy", else: "Terms of use"
    {:ok, assign(socket, page_title: title, title: title)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="ui-manuscript ms-signin">
      <main id={"legal-#{@live_action}"} class="ms-signin-card ms-legal">
        <a href={~p"/"} class="ms-signin-brand">Tales Forge</a>
        <h1>{@title}</h1>
        <.privacy :if={@live_action == :privacy} />
        <.terms :if={@live_action == :terms} />
        <a href={~p"/"} class="ms-signin-back">Back to the front door</a>
      </main>
    </div>
    """
  end

  defp privacy(assigns) do
    ~H"""
    <p>
      Tales Forge is run by Whyse AB (organisation number 556406-9259) in Stockholm, Sweden. European privacy law (the GDPR) applies.
    </p>

    <h2>What we collect, and why</h2>
    <p>
      If you sign in with X, we keep your X account id and current handle. The id still works if you change your handle. If you are not on the allow-list, you go on a waitlist. Reviewers can use an access code instead; that does not create a player account.
    </p>
    <p>
      We use X only to read your handle when you sign in, then hand the access back. We never read your posts or who you follow.
    </p>
    <p>
      Anyone can check this. The code that talks to X is public: <a
        href="https://github.com/whyse-ab/ex-tales-forge/blob/main/lib/ex_tales_forge/accounts/player_auth/x.ex"
        target="_blank"
        rel="noopener"
      >see how sign-in with X works on GitHub</a>.
    </p>
    <p>
      When you play, we keep your tale — the character you make, what you type, the game master's replies, and the game's state — so the game can run and you can continue later. We also keep a short record of each AI call (model, tokens, cost, and purpose), not the full prompt.
    </p>
    <p>
      Team GitHub sign-in keeps the login and email in the session cookie and on those turns.
    </p>

    <h2>What we do not collect</h2>
    <p>
      We do not store X sign-in tokens, read or write your posts (X requires that permission for the profile call), use advertising or analytics cookies, or sell your data.
    </p>

    <h2>Who processes it</h2>
    <p>
      The site and database run on Fly.io in Stockholm. To run a turn we send what you typed, and enough tale context, to TypeSafe (to read your intent) and to xAI, Grok (to write the next passage and to make a portrait). We send them no X id or email. They handle that text under their own terms. X handles the sign-in under its own terms.
    </p>

    <h2>Cookies</h2>
    <p>
      One sign-in cookie, <code>_ex_tales_forge_key</code>, keeps you signed in for up to 30 days (Secure, SameSite=Lax, signed so it cannot be altered). For players it holds only your player id. Your theme stays in your browser, not as a cookie.
    </p>

    <h2>How long we keep it</h2>
    <p>
      We keep your account, tales and AI-call records for as long as your account exists. If you ask us to delete your account, we delete it and everything tied to it within 30 days. Backups drop it as they expire.
    </p>
    <p>
      Like any website, our hosting keeps ordinary server logs, which can include IP addresses, to keep the site secure and working.
    </p>

    <h2>Your rights</h2>
    <p>
      You can ask to see, correct or delete what we hold, to restrict or object to our use of it, or to get a copy. To do that, send a direct message on X to <a href="https://x.com/fpahlen">@fpahlen</a>. You can also complain to the Swedish privacy authority, IMY.
    </p>
    """
  end

  defp terms(assigns) do
    ~H"""
    <p>
      Tales Forge is an early hobby game from Whyse AB (organisation number 556406-9259), Stockholm, Sweden. We offer it as it stands, with no promise that it will always work, stay available, or stay the same. You play it at your own risk.
    </p>
    <p>
      The game master is an AI. The text it writes can be wrong, odd, or off the world's lore. Treat it as a story, not as advice.
    </p>
    <p>
      Sign-in is by invitation or waitlist: we may admit you, leave you waiting, or later remove access. Reviewers may also use an access code. We cap how much the AI can spend, so a tale cannot run away with cost: one US dollar per tale, and ten US dollars a day for everyone together. Play may pause when a cap is reached.
    </p>
    <p>
      Use the game reasonably. Do not try to break in, to overload it, or to use it to harm other people. We may end a session or an account if this is not followed.
    </p>
    <p>
      The source code is free software under the GNU Affero General Public License, version 3 (AGPL-3.0). You can read the licence in the <a href="https://github.com/whyse-ab/ex-tales-forge">repository</a>.
    </p>
    <p>These terms are governed by Swedish law.</p>
    <p>Our <a href={~p"/privacy"}>privacy</a> page explains what we collect.</p>
    """
  end
end
