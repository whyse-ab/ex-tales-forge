defmodule TalesForgeWeb.AdminLive.TurnLive.Show do
  @moduledoc """
  Admin: one turn of a game session, read only. It shows what went into the
  turn (the player's text, Jev's read, the rules that fired, the GM's input)
  and what came out (the GM's reply, what moved, each character's memories).
  The data is `TalesForge.TurnView`. The page has no form and no edit.
  """

  use TalesForgeWeb, :live_view

  import TalesForgeWeb.AdminComponents

  alias TalesForge.Admin
  alias TalesForge.TurnView

  @impl true
  def mount(%{"id" => session_id}, _session, socket) do
    {:ok, assign(socket, :session, Admin.get_session!(session_id))}
  end

  @impl true
  def handle_params(%{"n" => n}, _uri, %{assigns: %{session: session}} = socket) do
    with {number, ""} <- Integer.parse(n),
         {:ok, view} <- TurnView.get(session.id, number) do
      {:noreply, socket |> assign(:page_title, "Turn #{number}") |> assign(:view, view)}
    else
      _ ->
        {:noreply,
         socket
         |> put_flash(:error, "No turn #{inspect(n)} in this session.")
         |> push_navigate(to: ~p"/admin/play/sessions/#{session.id}/turns")}
    end
  end

  @impl true
  def render(%{view: view} = assigns) do
    messages = get_in(view.record || %{}, [Access.key(:gm_prompt, %{}), "messages"]) || []

    assigns =
      assign(assigns,
        messages: messages,
        outcome: payload(view.events, "turn.outcome"),
        reply: payload(view.events, "gm_reasoning")["gm_reply"],
        checks: Enum.reject(view.events, &(&1.kind in ~w(gm_reasoning turn.outcome world_fact)))
      )

    ~H"""
    <Layouts.admin
      socket={@socket}
      flash={@flash}
      active="sessions"
      page={"Turn #{@view.turn.turn_number}"}
      full
    >
      <header class="space-y-2">
        <.link
          navigate={~p"/admin/play/sessions/#{@session.id}/turns"}
          class="text-sm text-[var(--paper-accent)]"
        >
          ← Turns of {@session.name}
        </.link>
        <div class="flex flex-wrap items-center justify-between gap-3">
          <h2 class="font-serif text-2xl font-bold text-[var(--paper-ink)]">
            Turn {@view.turn.turn_number}
            <span class="text-sm font-normal text-[var(--paper-muted)]">
              · tick {@view.tick || "—"} · read only
            </span>
          </h2>
          <nav id="turn-nav" aria-label="Turns" class="flex gap-4 text-sm">
            <.link
              :if={@view.prev}
              patch={~p"/admin/play/sessions/#{@session.id}/turns/#{@view.prev}"}
              class="text-[var(--paper-accent)]"
            >
              ← Turn {@view.prev}
            </.link>
            <.link
              :if={@view.next}
              patch={~p"/admin/play/sessions/#{@session.id}/turns/#{@view.next}"}
              class="text-[var(--paper-accent)]"
            >
              Turn {@view.next} →
            </.link>
          </nav>
        </div>
        <p :if={@view.by_tick} id="turn-by-tick" class="text-sm text-[var(--paper-muted)]">
          <.by_tick />
          This turn has no turn number on its events. They are matched by tick, so turns that share the tick can mix.
        </p>
        <p :if={!@view.record} id="turn-no-record" class="text-sm text-[var(--paper-muted)]">
          No turn record: the GM input and the purses of this turn were not stored.
        </p>
      </header>

      <div class="grid gap-4 min-[1440px]:grid-cols-[minmax(0,1fr)_minmax(0,1.4fr)_minmax(0,1fr)]">
        <div class="min-w-0 space-y-4">
          <.section_card id="turn-player" title="Player text">
            <pre class="whitespace-pre-wrap rounded bg-[var(--paper-bg)] p-3 text-sm">{@view.turn.player_action}</pre>
          </.section_card>

          <.section_card id="turn-jev" title="Jev's read">
            <p :if={!@view.jev} class="text-sm text-[var(--paper-muted)]">
              No Jev read stored for this turn.
            </p>
            <p :if={@view.jev} class="text-sm">
              <span class="font-semibold">{@view.jev["band"] || "—"}</span>
              · {@view.jev["action"] || "—"}
            </p>
            <pre :if={@view.jev} class="overflow-x-auto rounded bg-[var(--paper-bg)] p-3 text-xs">{Admin.encode_json(@view.jev)}</pre>
          </.section_card>

          <.section_card id="turn-rules" title="Rules fired">
            <dl class="grid grid-cols-[auto_minmax(0,1fr)] gap-x-3 gap-y-1 text-sm">
              <%= for {key, value} <- filled(@view.turn.mechanical_resolution) do %>
                <dt class="text-[var(--paper-muted)]">{key}</dt>
                <dd class="break-words">{plain(value)}</dd>
              <% end %>
            </dl>
            <ul :if={@outcome["actions"] not in [nil, []]} id="turn-actions" class="space-y-1 text-sm">
              <li :for={a <- @outcome["actions"]}>
                {a["type"]} {a["target"]} · {a["handler"] || "—"} · {a["status"]}
                <span :if={a["reason"]} class="text-[var(--paper-muted)]">({a["reason"]})</span>
              </li>
            </ul>
            <ul :if={@checks != []} id="turn-checks" class="space-y-1 text-sm">
              <li :for={e <- @checks}>
                <span class="font-mono text-xs">{e.kind}</span>
                <span class="text-[var(--paper-muted)]">{plain(e.payload)}</span>
              </li>
            </ul>
          </.section_card>
        </div>

        <div class="min-w-0 space-y-4">
          <.section_card id="turn-prompt" title="GM input">
            <p :if={@messages == []} class="text-sm text-[var(--paper-muted)]">
              Not stored for this turn.
            </p>
            <div :if={@messages != []} class="space-y-2">
              <button
                id="copy-prompt"
                type="button"
                phx-hook=".CopyPrompt"
                data-source="prompt-text"
                class="rounded border border-[var(--paper-rule)] px-3 py-1 text-sm text-[var(--paper-accent)]"
              >
                Copy full prompt
              </button>
              <pre id="prompt-text" hidden>{TurnView.prompt_text(@messages)}</pre>
              <details
                :for={{m, i} <- Enum.with_index(@messages)}
                id={"prompt-message-#{i}"}
                class="rounded border border-[var(--paper-rule)]"
              >
                <summary class="cursor-pointer px-3 py-1 text-sm">
                  <span class="font-semibold">{m["role"]}</span>
                  <span class="text-[var(--paper-muted)]">
                    · {String.length(TurnView.content(m["content"]))} characters
                  </span>
                </summary>
                <pre class="whitespace-pre-wrap p-3 text-xs">{TurnView.content(m["content"])}</pre>
              </details>
            </div>
            <script :type={Phoenix.LiveView.ColocatedHook} name=".CopyPrompt">
              export default {
                mounted() {
                  this.el.addEventListener("click", async () => {
                    const text = document.getElementById(this.el.dataset.source).textContent
                    await navigator.clipboard.writeText(text)
                    const label = this.el.textContent
                    this.el.textContent = "Copied"
                    setTimeout(() => { this.el.textContent = label }, 1500)
                  })
                }
              }
            </script>
          </.section_card>

          <.section_card id="turn-output" title="GM output">
            <h3 class="play-label text-[var(--paper-muted)]">Narrative</h3>
            <pre class="whitespace-pre-wrap rounded bg-[var(--paper-bg)] p-3 text-sm">{@view.turn.narrative}</pre>
            <details :if={@reply} class="rounded border border-[var(--paper-rule)]">
              <summary class="cursor-pointer px-3 py-1 text-sm">Raw GM reply</summary>
              <pre class="whitespace-pre-wrap p-3 text-xs">{TurnView.content(@reply)}</pre>
            </details>
          </.section_card>
        </div>

        <div class="min-w-0 space-y-4">
          <.section_card id="turn-moved" title="What moved">
            <p :if={@outcome == %{}} class="text-sm text-[var(--paper-muted)]">
              No outcome record for this turn.
            </p>
            <dl
              :if={@outcome != %{}}
              class="grid grid-cols-[auto_minmax(0,1fr)] gap-x-3 gap-y-1 text-sm"
            >
              <dt class="text-[var(--paper-muted)]">Coins</dt>
              <dd>
                {@outcome["coins"]["before_copper"]} → {@outcome["coins"]["after_copper"]} copper
              </dd>
              <dt class="text-[var(--paper-muted)]">Items</dt>
              <dd>
                +{plain(@outcome["items"]["gained"])} −{plain(@outcome["items"]["lost"])}
              </dd>
              <dt class="text-[var(--paper-muted)]">Clock</dt>
              <dd>
                tick {@outcome["clock"]["tick_before"]} → {@outcome["clock"]["tick_after"]} · {@outcome[
                  "clock"
                ]["time"]}
              </dd>
              <dt class="text-[var(--paper-muted)]">Place</dt>
              <dd>{@outcome["location"]["from"]} → {@outcome["location"]["to"]}</dd>
            </dl>
          </.section_card>

          <.section_card id="turn-characters" title="Characters and memories">
            <table class="min-w-full text-sm">
              <thead class="text-left text-[var(--paper-muted)]">
                <tr>
                  <th class="py-1 pr-3">Character</th>
                  <th class="py-1 pr-3">Place · coins</th>
                  <th class="py-1">Memories: this turn / total</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-[var(--paper-rule)]">
                <tr :for={c <- @view.characters} id={"turn-character-#{c.slug}"}>
                  <td class="py-1 pr-3 align-top">
                    <.link
                      :if={c.pack?}
                      navigate={~p"/admin/play/sessions/#{@session.id}/characters/#{c.slug}"}
                      class="text-[var(--paper-accent)]"
                    >
                      {c.name || c.slug}
                    </.link>
                    <span :if={!c.pack?}>{c.name || c.slug}</span>
                  </td>
                  <td class="py-1 pr-3 align-top">{c.location_id || "—"} · {plain(c.coins)}</td>
                  <td class="py-1 align-top">
                    {c.memories.this} / {c.memories.total}
                    <span :if={c.memories.this_by_tick + c.memories.total_by_tick > 0}>
                      · +{c.memories.this_by_tick} / +{c.memories.total_by_tick} <.by_tick />
                    </span>
                  </td>
                </tr>
              </tbody>
            </table>
          </.section_card>
        </div>
      </div>
    </Layouts.admin>
    """
  end

  defp by_tick(assigns) do
    ~H"""
    <span class="rounded border border-[var(--paper-rule)] px-1.5 text-xs text-[var(--paper-muted)]">by tick</span>
    """
  end

  defp payload(events, kind) do
    case Enum.find(events, &(&1.kind == kind)) do
      nil -> %{}
      event -> event.payload
    end
  end

  # The fields of a map that have a value, by name.
  defp filled(map), do: map |> Enum.reject(fn {_k, v} -> v in [nil, [], %{}] end) |> Enum.sort()

  defp plain(value) when is_binary(value), do: value
  defp plain(value), do: Jason.encode!(value)
end
