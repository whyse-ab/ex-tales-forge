defmodule TalesForgeWeb.SignInLive do
  @moduledoc """
  The sign-in card (Slick's `signin` mock, manuscript skin): "Sign in with
  GitHub" for members of the Tales Forge GitHub team (ADMIN_GITHUB_TEAM).
  Players reach it at `/sign-in` from the front door and the play pages; the
  admin pages send to the same card at `/admin/login`. A `?return_to=` path
  (same-origin only) is passed on, so the sign-in lands on the page that was
  asked for. A signed-in visitor goes on at once.
  """

  use TalesForgeWeb, :public_live_view

  alias TalesForge.AdminAuth
  alias TalesForge.AdminAuth.GitHub

  @impl true
  def mount(params, _session, socket) do
    return_to = AdminAuth.safe_return_to(params["return_to"])

    if socket.assigns[:admin_email] do
      {:ok, push_navigate(socket, to: return_to || home(socket.assigns.live_action))}
    else
      {:ok,
       assign(socket,
         page_title: "Sign in",
         github_enabled: GitHub.enabled?(),
         login_href: login_href(return_to)
       )}
    end
  end

  defp home(:admin), do: ~p"/admin"
  defp home(_action), do: ~p"/"

  # The sign-in button carries the page to return to (same-origin only).
  defp login_href(nil), do: ~p"/admin/auth/github"
  defp login_href(path), do: ~p"/admin/auth/github?#{[return_to: path]}"

  @impl true
  def render(assigns) do
    ~H"""
    <div class="ui-manuscript ms-signin">
      <main class="ms-signin-card">
        <a href={~p"/"} class="ms-signin-brand">Tales Forge</a>
        <h1>Sign in</h1>
        <p>Tales Forge is open to the team on GitHub for now.</p>
        <a :if={@github_enabled} id="github-login" href={@login_href} class="ms-signin-github">
          <svg viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
            <path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.013 8.013 0 0016 8c0-4.42-3.58-8-8-8z" />
          </svg>
          Sign in with GitHub
        </a>
        <p :if={!@github_enabled} id="github-login-off" class="ms-signin-small">
          GitHub sign-in isn't set up on this server, so nobody can sign in yet.
        </p>
        <a href={~p"/"} id="sign-in-back" class="ms-signin-back">Back to the front door</a>
      </main>
    </div>
    <Layouts.flash_group flash={@flash} />
    """
  end
end
