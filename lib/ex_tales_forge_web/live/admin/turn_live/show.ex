defmodule TalesForgeWeb.AdminLive.TurnLive.Show do
  @moduledoc """
  Admin: the read-only view of one turn (card A1, #812),
  `/admin/play/sessions/:id/turns/:n`.

  It shows what the player wrote, how Jev read it, the roll, what moved, the
  rules that fired, the full GM prompt and the GM reply, with the place and
  the characters present. It reads stored data only (`TalesForge.Ops.Admin.turn_view/2`)
  and has no form and no event that writes.

  Since A1b-UI (#829) the header has previous and next links ("Turn n of m").
  The left and right arrow keys follow them in the browser. Each section shows
  its line diff against the previous turn (`TalesForge.Ops.Admin.turn_diff/2`). One
  page-level link pair, "Changes / Full", sets `?view=full`
  (`docs/decisions/0006-turn-view-diff.md`). Links only, so the page stays
  read-only.

  The page uses the full browser width. At 1440 px and wider it has three
  columns: Input, World and GM (a default Fredrik can change,
  `docs/decisions/0005-turn-view-columns.md`). Below 1440 px the columns stack.
  """

  use TalesForgeWeb, :live_view

  import TalesForgeWeb.AdminComponents
  import TalesForgeWeb.AdminLive.TurnLive.Changes

  alias TalesForge.Game.PlayPanel
  alias TalesForge.Ops.Admin
  alias TalesForge.Turn.Rules.RollLine
  alias TalesForgeWeb.AdminLive.TurnLive.Changes

  @impl true
  def mount(%{"id" => session_id}, _session, socket) do
    {:ok, assign(socket, :session, Admin.get_session!(session_id))}
  end

  @impl true
  def handle_params(%{"n" => n} = params, _uri, socket) do
    session = socket.assigns.session
    number = parse_number(n)
    view = number && Admin.turn_view(session, number)
    previous = if view && number > 1, do: Admin.turn_view(session, number - 1)
    full = params["view"] == "full"

    {:noreply,
     assign(socket,
       page_title: "Turn #{n}",
       number: n,
       at: number,
       last: Admin.last_turn_number(session),
       full: full,
       view: view,
       diffs: Changes.diffs(view, previous, full)
     )}
  end

  defp parse_number(n) do
    case Integer.parse(n) do
      {number, ""} when number > 0 -> number
      _ -> nil
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin socket={@socket} flash={@flash} active="sessions" page={"Turn #{@number}"}>
      <%!-- The marker that gives this page the full browser width (app.css). --%>
      <span id="turn-view-full-width" hidden></span>
      <header class="space-y-2">
        <.link
          navigate={~p"/admin/play/sessions/#{@session.id}/turns"}
          class="text-sm text-[var(--paper-accent)]"
        >
          ← Turns of {@session.name}
        </.link>
        <div class="flex flex-wrap items-center gap-3">
          <h2 class="font-serif text-2xl font-bold text-[var(--paper-ink)]">Turn {@number}</h2>
          <nav
            :if={@view}
            id="turn-step"
            phx-hook=".TurnKeys"
            aria-label="Step through turns"
            class="flex items-center gap-2 text-sm"
          >
            <.step
              id="turn-prev"
              key="ArrowLeft"
              label="← Previous"
              to={if @at > 1, do: turn_path(@session, @at - 1, @full)}
            />
            <span id="turn-position">Turn {@at} of {@last}</span>
            <.step
              id="turn-next"
              key="ArrowRight"
              label="Next →"
              to={if @at < @last, do: turn_path(@session, @at + 1, @full)}
            />
          </nav>
          <nav
            :if={@view}
            id="turn-mode"
            aria-label="Changes or full content"
            class="flex gap-2 text-sm"
          >
            <.link
              id="turn-mode-changes"
              patch={turn_path(@session, @at, false)}
              aria-current={if not @full, do: "page"}
              class="rounded px-2 py-1 aria-[current=page]:bg-[var(--paper-panel)] aria-[current=page]:font-semibold"
            >
              Changes
            </.link>
            <.link
              id="turn-mode-full"
              patch={turn_path(@session, @at, true)}
              aria-current={if @full, do: "page"}
              class="rounded px-2 py-1 aria-[current=page]:bg-[var(--paper-panel)] aria-[current=page]:font-semibold"
            >
              Full
            </.link>
          </nav>
        </div>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".TurnKeys">
          // The left and right arrow keys follow the previous and next links.
          // The keys do nothing while focus is in a text field or while a
          // modifier key is held. The links are patch links, so no event writes.
          export default {
            mounted() {
              this.onKey = (e) => {
                if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return
                if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return
                const t = e.target
                if (t.isContentEditable || (t.closest && t.closest("input, textarea, select"))) return
                const link = this.el.querySelector(`a[data-turn-key="${e.key}"]`)
                if (!link) return
                e.preventDefault()
                link.click()
              }
              window.addEventListener("keydown", this.onKey)
            },
            destroyed() { window.removeEventListener("keydown", this.onKey) }
          }
        </script>
        <p class="text-sm text-[var(--paper-muted)]">
          Read-only view of one turn. <span class="font-mono">{@session.id}</span>
        </p>
      </header>

      <p
        :if={is_nil(@view)}
        id="turn-not-found"
        class="rounded-lg border border-[var(--paper-rule)] bg-[var(--paper-panel)] p-4 text-sm"
      >
        This session has no turn {@number}.
      </p>

      <div
        :if={@view}
        id="turn-view"
        class="grid grid-cols-1 items-start gap-4 min-[1440px]:grid-cols-3"
      >
        <section
          id="turn-column-input"
          aria-labelledby="turn-column-input-title"
          class="min-w-0 space-y-4"
        >
          <h3 id="turn-column-input-title" class="play-label text-[var(--paper-accent)]">Input</h3>
          <.player_text turn={@view.turn} diff={@diffs["turn-player-text"]} />
          <.jev_read intent={@view.intent} diff={@diffs["turn-jev-read"]} />
          <.roll turn={@view.turn} diff={@diffs["turn-roll"]} />
        </section>

        <section
          id="turn-column-world"
          aria-labelledby="turn-column-world-title"
          class="min-w-0 space-y-4"
        >
          <h3 id="turn-column-world-title" class="play-label text-[var(--paper-accent)]">World</h3>
          <.what_moved outcome={@view.outcome} diff={@diffs["turn-what-moved"]} />
          <.rules_fired rules={@view.rules} diff={@diffs["turn-rules-fired"]} />
          <.purses purses={@view.purses} diff={@diffs["turn-npc-purses"]} />
          <.place_and_present
            place={@view.place}
            present={@view.present}
            session={@session}
            recorded={not is_nil(@view.record)}
            diff={@diffs["turn-place"]}
          />
        </section>

        <section id="turn-column-gm" aria-labelledby="turn-column-gm-title" class="min-w-0 space-y-4">
          <h3 id="turn-column-gm-title" class="play-label text-[var(--paper-accent)]">GM</h3>
          <.gm_prompt messages={@view.gm_prompt} diff={@diffs["turn-gm-prompt"]} />
          <.gm_reply turn={@view.turn} reasoning={@view.gm_reply} diff={@diffs["turn-gm-reply"]} />
        </section>
      </div>
    </Layouts.admin>
    """
  end

  # --- marks --------------------------------------------------------------------

  attr :text, :string, default: "Missing"

  defp missing(assigns) do
    ~H"""
    <p
      data-missing
      class="inline-block rounded bg-[var(--paper-warn-bg)] px-2 py-0.5 text-xs font-semibold text-[var(--paper-warn-ink)]"
    >
      {@text}
    </p>
    """
  end

  defp by_tick(assigns) do
    ~H"""
    <span
      data-by-tick
      class="ml-2 inline-block rounded bg-[var(--paper-info-bg)] px-2 py-0.5 text-xs font-semibold text-[var(--paper-info-ink)]"
    >
      by tick
    </span>
    """
  end

  # --- column 1: Input ----------------------------------------------------------

  attr :turn, :map, required: true
  attr :diff, :any, default: nil

  defp player_text(assigns) do
    ~H"""
    <.section_card id="turn-player-text" title="Player text">
      <.changes diff={@diff} label="Player text">
        <pre class="whitespace-pre-wrap rounded bg-[var(--paper-bg)] p-3 text-sm">{@turn.player_action}</pre>
      </.changes>
    </.section_card>
    """
  end

  attr :intent, :map, default: nil
  attr :diff, :any, default: nil

  defp jev_read(assigns) do
    ~H"""
    <.section_card id="turn-jev-read" title="Jev read">
      <.changes diff={@diff} label="Jev read">
        <.missing :if={is_nil(@intent)} text="Missing: no Jev read is stored for this turn." />
        <dl :if={@intent} class="grid gap-x-4 gap-y-1 text-sm sm:grid-cols-[8rem_minmax(0,1fr)]">
          <.field label="Band" value={@intent["band"]} />
          <.field label="Action" value={@intent["action"]} />
          <.field label="Target" value={@intent["target"]} />
          <.field label="Top 2" value={top2(@intent["top2"])} />
          <.field label="Confidence" value={confidence(@intent["confidence"])} />
          <.field label="Clarify candidates" value={candidates(@intent["clarify"])} />
          <.field :if={@intent["path"]} label="Reader" value={reader(@intent)} />
        </dl>
      </.changes>
    </.section_card>
    """
  end

  attr :turn, :map, required: true
  attr :diff, :any, default: nil

  defp roll(assigns) do
    assigns = assign(assigns, :line, RollLine.text(assigns.turn.mechanical_resolution))

    ~H"""
    <.section_card id="turn-roll" title="Roll and mechanical resolution">
      <.changes diff={@diff} label="Roll">
        <p :if={@line} class="text-sm">{@line}</p>
        <pre
          :if={@turn.mechanical_resolution not in [nil, %{}]}
          class="overflow-x-auto rounded bg-[var(--paper-bg)] p-3 text-xs"
        >{Admin.encode_json(@turn.mechanical_resolution)}</pre>
        <p :if={@turn.mechanical_resolution in [nil, %{}]} class="text-sm text-[var(--paper-muted)]">
          No mechanical resolution is stored for this turn.
        </p>
      </.changes>
    </.section_card>
    """
  end

  # --- column 2: World ----------------------------------------------------------

  attr :outcome, :map, default: nil
  attr :diff, :any, default: nil

  defp what_moved(assigns) do
    ~H"""
    <.section_card id="turn-what-moved" title="What moved">
      <.changes diff={@diff} label="What moved">
        <.missing :if={is_nil(@outcome)} text="Missing: no outcome record is stored for this turn." />
        <div :if={@outcome} class="space-y-2 text-sm">
          <p :if={@outcome.by_tick}><.by_tick /></p>
          <div>
            <h4 class="font-semibold">Actions</h4>
            <ul class="list-disc pl-5">
              <li :for={action <- List.wrap(@outcome.payload["actions"])}>{action_text(action)}</li>
            </ul>
            <p :if={List.wrap(@outcome.payload["actions"]) == []} class="text-[var(--paper-muted)]">
              No action.
            </p>
          </div>
          <dl class="grid gap-x-4 gap-y-1 sm:grid-cols-[8rem_minmax(0,1fr)]">
            <.field label="Player coins" value={coins_moved(@outcome.payload["coins"])} />
            <.field label="Items gained" value={items(@outcome.payload, "gained")} />
            <.field label="Items lost" value={items(@outcome.payload, "lost")} />
            <.field label="Clock" value={clock(@outcome.payload["clock"])} />
            <.field label="Location" value={location_moved(@outcome.payload["location"])} />
          </dl>
        </div>
      </.changes>
    </.section_card>
    """
  end

  attr :rules, :list, required: true
  attr :diff, :any, default: nil

  defp rules_fired(assigns) do
    ~H"""
    <.section_card id="turn-rules-fired" title="Rules fired">
      <.changes diff={@diff} label="Rules fired">
        <p :if={@rules == []} class="text-sm text-[var(--paper-muted)]">
          No premise or prose finding is stored for this turn.
        </p>
        <div :for={rule <- @rules} class="space-y-1 text-sm" data-rule={rule.kind}>
          <h4 class="font-semibold">
            {rule_label(rule.kind)}<.by_tick :if={rule.by_tick} />
          </h4>
          <ul class="list-disc pl-5">
            <li :for={line <- rule_lines(rule)}>{line}</li>
          </ul>
        </div>
      </.changes>
    </.section_card>
    """
  end

  attr :purses, :map, default: nil
  attr :diff, :any, default: nil

  defp purses(assigns) do
    ~H"""
    <.section_card id="turn-npc-purses" title="NPC purses after the turn">
      <.changes diff={@diff} label="NPC purses">
        <.missing
          :if={is_nil(@purses)}
          text="Missing: no turn record is stored for this turn (turns before A1b have none)."
        />
        <table :if={@purses} class="min-w-full text-sm">
          <thead class="text-left text-[var(--paper-muted)]">
            <tr>
              <th class="py-1 pr-3">Character</th>
              <th class="py-1 pr-3">Place</th>
              <th class="py-1">Coins</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={{slug, purse} <- Enum.sort(@purses)} data-purse={slug}>
              <td class="py-1 pr-3 font-mono">{slug}</td>
              <td class="py-1 pr-3">{purse["location_id"] || "—"}</td>
              <td class="py-1">{PlayPanel.format_coins(purse["coins"])}</td>
            </tr>
          </tbody>
        </table>
      </.changes>
    </.section_card>
    """
  end

  attr :place, :map, default: nil
  attr :present, :list, required: true
  attr :session, :map, required: true
  attr :recorded, :boolean, required: true
  attr :diff, :any, default: nil

  defp place_and_present(assigns) do
    ~H"""
    <.section_card id="turn-place" title="Place and characters present">
      <.changes diff={@diff} label="Place">
        <.missing
          :if={is_nil(@place)}
          text="Missing: the place of this turn is not stored (it comes from the outcome record)."
        />
        <div :if={@place} class="space-y-2 text-sm">
          <p>
            Place: <span class="font-semibold" data-place={@place.id}>{@place.name}</span>
            <span :if={@place.name != @place.id} class="font-mono text-xs text-[var(--paper-muted)]">
              {@place.id}
            </span>
            <span class="text-[var(--paper-muted)]">(no place page yet: A2, #816)</span>
          </p>
          <div>
            <h4 class="font-semibold">Characters present</h4>
            <.missing
              :if={not @recorded}
              text="Missing: no turn record is stored, so who was present is not stored."
            />
            <p :if={@recorded and @present == []} class="text-[var(--paper-muted)]">
              No character is at this place in the stored purses.
            </p>
            <ul :if={@present != []} class="list-disc pl-5">
              <li :for={c <- @present} data-present={c.slug}>
                <.link
                  :if={c.linked}
                  navigate={~p"/admin/play/sessions/#{@session.id}/characters/#{c.slug}"}
                  class="text-[var(--paper-accent)] hover:underline"
                >
                  {c.name}
                </.link>
                <span :if={not c.linked}>{c.name}</span>
                <span :if={c.controller == "player"} class="text-[var(--paper-muted)]">(player)</span>
              </li>
            </ul>
          </div>
        </div>
      </.changes>
    </.section_card>
    """
  end

  # --- column 3: GM -------------------------------------------------------------

  attr :messages, :list, default: nil
  attr :diff, :any, default: nil

  defp gm_prompt(assigns) do
    assigns = assign(assigns, :text, prompt_text(assigns.messages))

    ~H"""
    <.section_card id="turn-gm-prompt" title="Full GM prompt">
      <.missing
        :if={is_nil(@messages)}
        text="Missing: no GM prompt is stored for this turn (turns before A1b have none)."
      />
      <div :if={@messages} class="space-y-2">
        <button
          type="button"
          id="copy-gm-prompt"
          phx-hook=".CopyPrompt"
          data-copy-target="gm-prompt-text"
          class="rounded border border-[var(--paper-rule)] px-3 py-1.5 text-sm"
        >
          Copy full prompt
        </button>
        <span id="copy-gm-prompt-status" role="status" class="ml-2 text-sm text-[var(--paper-muted)]"></span>
        <.changes diff={@diff} label="Prompt">
          <pre
            id="gm-prompt-text"
            class="max-h-[70vh] overflow-auto whitespace-pre-wrap rounded bg-[var(--paper-bg)] p-3 text-xs"
          >{@text}</pre>
        </.changes>
        <%!-- "Copy full prompt" copies the full text, also while the diff shows. --%>
        <pre :if={match?({:diff, _}, @diff)} id="gm-prompt-text" hidden>{@text}</pre>
      </div>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".CopyPrompt">
        // Copies the stored GM prompt to the clipboard. Runs in the browser only.
        export default {
          mounted() {
            this.el.addEventListener("click", async () => {
              const source = document.getElementById(this.el.dataset.copyTarget)
              const status = document.getElementById("copy-gm-prompt-status")
              try {
                await navigator.clipboard.writeText(source ? source.textContent : "")
                if (status) status.textContent = "Copied."
              } catch (_error) {
                if (status) status.textContent = "The browser did not allow copying. Select the text and copy it."
              }
            })
          }
        }
      </script>
    </.section_card>
    """
  end

  attr :turn, :map, required: true
  attr :reasoning, :map, default: nil
  attr :diff, :any, default: nil

  defp gm_reply(assigns) do
    raw = assigns.reasoning && assigns.reasoning.payload["gm_reply"]
    assigns = assign(assigns, :raw, raw)

    ~H"""
    <.section_card id="turn-gm-reply" title="GM reply">
      <.changes diff={@diff} label="GM reply">
        <h4 class="font-semibold text-sm">Narrative</h4>
        <pre
          :if={@turn.narrative not in [nil, ""]}
          class="whitespace-pre-wrap rounded bg-[var(--paper-bg)] p-3 text-sm"
        >{@turn.narrative}</pre>
        <.missing
          :if={@turn.narrative in [nil, ""]}
          text="Missing: no narrative is stored for this turn."
        />
        <h4 class="font-semibold text-sm">
          Raw GM reply (gm_reasoning)<.by_tick :if={@reasoning && @reasoning.by_tick} />
        </h4>
        <pre
          :if={@raw}
          class="max-h-[50vh] overflow-auto whitespace-pre-wrap rounded bg-[var(--paper-bg)] p-3 text-xs"
        >{Admin.encode_json(@raw)}</pre>
        <.missing :if={is_nil(@raw)} text="Missing: no raw GM reply is stored for this turn." />
      </.changes>
    </.section_card>
    """
  end

  # --- small display helpers ----------------------------------------------------

  attr :label, :string, required: true
  attr :value, :any, required: true

  defp field(assigns) do
    ~H"""
    <dt class="text-[var(--paper-muted)]">{@label}</dt>
    <dd class="min-w-0 break-words">{display(@value)}</dd>
    """
  end

  defp display(nil), do: "—"
  defp display(""), do: "—"
  defp display(value) when is_binary(value), do: value
  defp display(value) when is_number(value) or is_boolean(value), do: to_string(value)
  defp display(value), do: Jason.encode!(value)

  defp top2(list) when is_list(list) and list != [] do
    Enum.map_join(list, ", ", fn
      [label, p] -> "#{label} #{confidence(p)}"
      other -> display(other)
    end)
  end

  defp top2(_top2), do: nil

  defp confidence(p) when is_float(p), do: :erlang.float_to_binary(p, decimals: 2)
  defp confidence(p) when is_integer(p), do: to_string(p)
  defp confidence(_p), do: nil

  defp candidates(list) when is_list(list) and list != [] do
    Enum.map_join(list, "; ", fn
      c when is_binary(c) -> c
      c -> Jason.encode!(c)
    end)
  end

  defp candidates(_candidates), do: nil

  defp reader(%{"path" => path} = intent) do
    case intent["reason"] do
      nil -> path
      reason -> "#{path} (#{reason})"
    end
  end

  defp action_text(%{} = action) do
    target = if action["target"] in [nil, ""], do: "", else: " (#{action["target"]})"
    status = action["status"] || "no status"

    reason =
      if status == "rejected" and action["reason"], do: ". Reason: #{action["reason"]}", else: ""

    "#{String.capitalize(status)}: #{action["type"]}#{target}#{reason}"
  end

  defp action_text(other), do: display(other)

  defp coins_moved(%{"before_copper" => before_copper, "after_copper" => after_copper}) do
    "#{before_copper} → #{after_copper} copper"
  end

  defp coins_moved(_coins), do: nil

  defp items(payload, key) do
    case get_in(payload, ["items", key]) do
      list when is_list(list) and list != [] ->
        Enum.map_join(list, ", ", &"#{&1["quantity"]}x #{&1["name"] || &1["id"]}")

      [] ->
        "none"

      _ ->
        nil
    end
  end

  defp clock(%{"tick_before" => before_tick, "tick_after" => after_tick} = clock) do
    time = if clock["time"], do: ", #{clock["time"]}", else: ""
    "tick #{before_tick} → #{after_tick}#{time}"
  end

  defp clock(_clock), do: nil

  defp location_moved(%{"from" => from, "to" => to}) when from == to, do: "#{to} (no move)"
  defp location_moved(%{"from" => from, "to" => to}), do: "#{from} → #{to}"
  defp location_moved(_location), do: nil
end
