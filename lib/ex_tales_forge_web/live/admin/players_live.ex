defmodule TalesForgeWeb.AdminLive.PlayersLive do
  @moduledoc """
  `/admin/play/players`: the X players. The waitlist is first; "Approve"
  lets a player in at once (`TalesForge.Accounts.Players.approve/2`). "Revoke" closes
  an admitted player's access at the next request. "Delete all data" removes
  the player and everything tied to the player (`TalesForge.Accounts.Players.delete/1`),
  for a deletion request.
  """

  use TalesForgeWeb, :live_view

  import TalesForgeWeb.AdminComponents, only: [section_card: 1]

  alias TalesForge.Accounts.Players

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:page_title, "Players") |> load()}
  end

  @impl true
  def handle_event("approve", %{"id" => id}, socket) do
    {:noreply, socket |> after_change(Players.approve(id, socket.assigns.admin_email)) |> load()}
  end

  def handle_event("revoke", %{"id" => id}, socket) do
    {:noreply, socket |> after_change(Players.revoke(id)) |> load()}
  end

  def handle_event("delete", %{"id" => id}, socket) do
    case Players.delete(id) do
      {:ok, _summary} ->
        {:noreply,
         socket |> put_flash(:info, "The player and all their data are deleted.") |> load()}

      {:error, :not_found} ->
        {:noreply, socket |> put_flash(:error, "That player is already gone.") |> load()}
    end
  end

  defp after_change(socket, {:ok, player}),
    do: put_flash(socket, :info, "@#{player.x_username} is now #{player.status}.")

  defp after_change(socket, {:error, _reason}),
    do: put_flash(socket, :error, "The change did not save. Reload and try again.")

  defp load(socket) do
    {waiting, others} = Enum.split_with(Players.list_for_admin(), &(&1.status == "waitlisted"))
    assign(socket, waiting: waiting, others: others)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin socket={@socket} flash={@flash} active="players">
      <header class="space-y-1">
        <h1 class="font-serif text-2xl font-semibold text-[var(--paper-ink)]">
          Players and waitlist
        </h1>
        <p class="text-sm text-[var(--paper-muted)]">
          Players who sign in with X. An admit rule lets a player in at once; the others wait here for an approve.
        </p>
      </header>

      <.section_card id="players-waitlist" title="Waitlist">
        <p :if={@waiting == []} id="waitlist-empty" class="text-sm">The waitlist is empty.</p>
        <ul class="divide-y divide-[var(--paper-rule)]">
          <li :for={player <- @waiting} id={"player-#{player.id}"} class="player-row">
            <.who player={player} />
            <button
              type="button"
              phx-click="approve"
              phx-value-id={player.id}
              id={"approve-#{player.id}"}
              class="btn btn-sm btn-primary min-h-11"
            >
              Approve
            </button>
          </li>
        </ul>
      </.section_card>

      <.section_card id="players-all" title="Admitted and revoked">
        <p :if={@others == []} class="text-sm">No admitted player yet.</p>
        <ul class="divide-y divide-[var(--paper-rule)]">
          <li :for={player <- @others} id={"player-#{player.id}"} class="player-row">
            <.who player={player} />
            <button
              type="button"
              phx-click={if player.status == "admitted", do: "revoke", else: "approve"}
              phx-value-id={player.id}
              id={"#{if player.status == "admitted", do: "revoke", else: "approve"}-#{player.id}"}
              class="btn btn-sm min-h-11"
            >
              {if player.status == "admitted", do: "Revoke", else: "Approve"}
            </button>
          </li>
        </ul>
      </.section_card>
    </Layouts.admin>
    """
  end

  attr :player, :map, required: true

  defp who(assigns) do
    ~H"""
    <div class="min-w-0">
      <p class="font-medium text-[var(--paper-ink)]">@{@player.x_username}</p>
      <p class="text-sm text-[var(--paper-muted)]">
        {@player.status}{if @player.admit_reason,
          do: " (#{@player.admit_reason})"}
      </p>
      <button
        type="button"
        phx-click="delete"
        phx-value-id={@player.id}
        id={"delete-#{@player.id}"}
        data-confirm={"Delete @#{@player.x_username} and everything tied to this player? This cannot be undone."}
        class="mt-1 text-sm text-[var(--paper-accent)] underline min-h-11"
      >
        Delete all data
      </button>
    </div>
    """
  end
end
