defmodule TalesForgeWeb.SignInCard do
  @moduledoc """
  The sign-in card of `TalesForgeWeb.SignInLive` (Slick's `signin` mock,
  manuscript skin). Players sign in with X (`TalesForge.Accounts.PlayerAuth.X`);
  members of the Tales Forge GitHub team sign in with GitHub; reviewers type
  the access code while that login is on (`TalesForge.Accounts.ReviewerAuth`). Each
  way shows only when it is set up. The admin card (`/admin/login`) shows
  GitHub only.
  """

  use TalesForgeWeb, :html

  alias TalesForge.Accounts.AdminAuth.GitHub
  alias TalesForge.Accounts.PlayerAuth.X
  alias TalesForge.Accounts.ReviewerAuth

  @doc "The assigns of the card for the `action` (`:index` or `:admin`) and the page to return to."
  @spec options(atom(), String.t() | nil) :: map()
  def options(action, return_to) do
    player_card? = action == :index

    %{
      page_title: "Sign in",
      github_enabled: GitHub.enabled?(),
      x_enabled: player_card? and X.enabled?(),
      reviewer_enabled: player_card? and ReviewerAuth.enabled?(),
      login_href: with_return_to(~p"/admin/auth/github", return_to),
      x_href: with_return_to(~p"/auth/x", return_to)
    }
  end

  @doc "Where a signed-in visitor goes on: the admin home from the admin card, else home."
  @spec home(atom()) :: String.t()
  def home(:admin), do: ~p"/admin"
  def home(_action), do: ~p"/"

  # A sign-in button carries the page to return to (same-origin only).
  defp with_return_to(path, nil), do: path
  defp with_return_to(path, return_to), do: path <> "?" <> URI.encode_query(return_to: return_to)

  attr :flash, :map, required: true
  attr :github_enabled, :boolean, required: true
  attr :x_enabled, :boolean, required: true
  attr :reviewer_enabled, :boolean, required: true
  attr :login_href, :string, required: true
  attr :x_href, :string, required: true

  @doc "The card."
  def card(assigns) do
    ~H"""
    <div class="ui-manuscript ms-signin">
      <main class="ms-signin-card">
        <a href={~p"/"} class="ms-signin-brand">Tales Forge</a>
        <h1>Sign in</h1>
        <p :if={@x_enabled}>Sign in with X to play. The team signs in with GitHub.</p>
        <p :if={!@x_enabled}>Tales Forge is open to the team on GitHub for now.</p>
        <a :if={@x_enabled} id="x-login" href={@x_href} class="ms-signin-github ms-signin-x">
          <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
            <path d="M18.244 2.25h3.308l-7.227 8.26 8.502 11.24H16.17l-5.214-6.817L4.99 21.75H1.68l7.73-8.835L1.254 2.25H8.08l4.713 6.231zm-1.161 17.52h1.833L7.084 4.126H5.117z" />
          </svg>
          Sign in with X
        </a>
        <p :if={@x_enabled} id="x-login-note" class="ms-signin-small">
          We use X only to read your handle when you sign in, then hand the access back. We never read your posts or who you follow. <a
            href="https://github.com/whyse-ab/ex-tales-forge/blob/main/lib/ex_tales_forge/accounts/player_auth/x.ex"
            target="_blank"
            rel="noopener"
          >See the code</a>.
        </p>
        <a :if={@github_enabled} id="github-login" href={@login_href} class="ms-signin-github">
          <svg viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
            <path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.013 8.013 0 0016 8c0-4.42-3.58-8-8-8z" />
          </svg>
          Sign in with GitHub
        </a>
        <p :if={!@github_enabled and !@x_enabled} id="github-login-off" class="ms-signin-small">
          Sign-in opens when the server has its GitHub or X keys.
        </p>
        <form
          :if={@reviewer_enabled}
          id="reviewer-login"
          action={~p"/sign-in/reviewer"}
          method="post"
          class="ms-signin-code"
        >
          <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
          <label for="reviewer-code">Reviewer access code</label>
          <input id="reviewer-code" name="code" type="password" autocomplete="off" required />
          <button type="submit">Sign in as a reviewer</button>
        </form>
        <a href={~p"/"} id="sign-in-back" class="ms-signin-back">Back to the front door</a>
      </main>
    </div>
    <TalesForgeWeb.Layouts.flash_group flash={@flash} />
    """
  end
end
