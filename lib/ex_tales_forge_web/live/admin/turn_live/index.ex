defmodule TalesForgeWeb.AdminLive.TurnLive.Index do
  @moduledoc """
  Admin: the turns of one game session.
  """

  use TalesForgeWeb, :live_view

  alias TalesForge.Ops.Admin

  @impl true
  def mount(%{"id" => session_id}, _session, socket) do
    session = Admin.get_session!(session_id)
    turns = Admin.list_turns(session_id)

    {:ok,
     socket
     |> assign(:page_title, "Turns")
     |> assign(:session, session)
     |> assign(:turns, turns)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin socket={@socket} flash={@flash} active="sessions">
      <header class="space-y-2">
        <.link
          navigate={~p"/admin/play/sessions/#{@session.id}"}
          class="text-sm text-[var(--paper-accent)]"
        >
          ← {@session.name}
        </.link>
        <h2 class="font-serif text-2xl font-bold text-[var(--paper-ink)]">Turns</h2>
        <p class="text-sm text-[var(--paper-muted)]">Read-only audit trail.</p>
      </header>

      <div class="overflow-x-auto rounded-lg border border-[var(--paper-rule)]">
        <table class="min-w-full divide-y divide-[var(--paper-rule)] text-sm">
          <thead class="bg-[var(--paper-panel)] text-left text-[var(--paper-muted)]">
            <tr>
              <th class="px-4 py-2">#</th>
              <th class="px-4 py-2">Player action</th>
              <th class="px-4 py-2">Outcome</th>
              <th class="px-4 py-2">At</th>
              <th class="px-4 py-2"></th>
            </tr>
          </thead>
          <tbody class="divide-y divide-[var(--paper-rule)]">
            <tr :for={turn <- @turns}>
              <td class="px-4 py-3">{turn.turn_number}</td>
              <td class="px-4 py-3 max-w-md truncate">{turn.player_action}</td>
              <td class="px-4 py-3">{Map.get(turn.mechanical_resolution, "outcome", "—")}</td>
              <td class="px-4 py-3">{format_time(turn.inserted_at)}</td>
              <td class="px-4 py-3">
                <.link
                  navigate={~p"/admin/play/sessions/#{@session.id}/turns/#{turn.turn_number}"}
                  class="text-[var(--paper-accent)]"
                >
                  View
                </.link>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </Layouts.admin>
    """
  end

  defp format_time(nil), do: "—"

  defp format_time(%DateTime{} = dt) do
    Calendar.strftime(dt, "%Y-%m-%d %H:%M")
  end
end
