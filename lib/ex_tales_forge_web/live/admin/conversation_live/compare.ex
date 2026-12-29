defmodule TalesForgeWeb.AdminLive.ConversationLive.Compare do
  @moduledoc false

  use TalesForgeWeb, :live_view

  alias TalesForge.Ops.Conversations
  alias TalesForge.Ops.Conversations.Comparison
  alias TalesForge.Ops.Playtest

  @agreement_labels %{
    "agreed" => "Automatic score agreed with you.",
    "disagreed" => "Automatic score disagreed with you.",
    "tie" => "Automatic score was a tie.",
    "not_counted" => "Agreement was not counted."
  }

  @choice_labels %{
    "left" => "Left is more human and engaging.",
    "right" => "Right is more human and engaging.",
    "both_bad" => "Both are bad."
  }

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    if connected?(socket), do: Conversations.subscribe()

    case Conversations.get_round(id) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "This round is not found.")
         |> push_navigate(to: ~p"/admin/play/conversations")}

      round ->
        {:ok,
         assign(socket,
           page_title: "Compare round",
           round: round,
           note: "",
           choice_form: to_form(%{"note" => ""}, as: :choice)
         )}
    end
  end

  @impl true
  def handle_event("change_note", %{"choice" => %{"note" => note}}, socket) do
    {:noreply, assign(socket, note: note, choice_form: to_form(%{"note" => note}, as: :choice))}
  end

  def handle_event("choose", %{"pick" => pick}, socket) do
    case Conversations.choose_round(socket.assigns.round.id, pick, socket.assigns.note) do
      {:ok, round} ->
        {:noreply, assign(socket, :round, round)}

      {:error, message} ->
        {:noreply,
         socket
         |> put_flash(:error, message)
         |> assign(:round, Conversations.get_round(socket.assigns.round.id))}
    end
  end

  @impl true
  def handle_info({:conversation_updated, conv_id}, socket) do
    round = socket.assigns.round

    if conv_id in [round.left_conversation_id, round.right_conversation_id] do
      {:noreply, assign(socket, :round, Conversations.get_round(round.id))}
    else
      {:noreply, socket}
    end
  end

  defp character_names(%{left_conversation: %{setups: %{"a" => a, "b" => b}}}),
    do: "#{a["name"]} and #{b["name"]}"

  defp winner?(%{winner_setup_version_id: id}, %{setup_version_id: id}) when is_binary(id),
    do: true

  defp winner?(_round, _conv), do: false

  defp version_name(%{setup_version: %{name: name}}), do: name
  defp version_name(_conv), do: "Setup"

  defp score_text(%{judge_score: score}) when is_integer(score), do: "#{score} / 5"
  defp score_text(_conv), do: "No score"

  defp choice_label(choice), do: Map.get(@choice_labels, choice, choice)
  defp agreement_label(agreement), do: Map.get(@agreement_labels, agreement, "")

  defp usd(micro_usd), do: :erlang.float_to_binary(to_float(micro_usd) / 1_000_000, decimals: 4)

  defp to_float(%Decimal{} = d), do: Decimal.to_float(d)
  defp to_float(n), do: n

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin socket={@socket} flash={@flash} active="conversations" page="Compare">
      <% r = @round %>
      <header>
        <h2 class="font-serif text-2xl font-bold text-[var(--paper-ink)]">
          Compare: {character_names(r)}
        </h2>
        <p class="text-sm text-[var(--paper-muted)]">{r.left_conversation.scenario["text"]}</p>
        <.link navigate={~p"/admin/play/conversations"} class="text-sm underline">
          All conversations
        </.link>
      </header>

      <section
        :if={r.status == "running"}
        id="round-running"
        class="mt-6 rounded-lg border border-[var(--paper-rule)] p-4"
      >
        <p class="font-bold">Running</p>
        <p class="mt-1 text-sm text-[var(--paper-muted)]">
          Waiting for both conversations to finish. This round cannot be compared yet.
        </p>
      </section>

      <section
        :if={r.status == "failed"}
        id="round-failed"
        class="mt-6 rounded-lg border border-[var(--paper-rule)] p-4"
      >
        <p class="font-bold">Failed</p>
        <p class="mt-1 text-sm">This round failed and cannot be compared.</p>
        <p
          :if={r.failure_reason}
          id="round-failure-reason"
          class="mt-1 text-sm text-[var(--paper-muted)]"
        >
          Reason: {r.failure_reason}
        </p>
      </section>

      <section
        :if={r.status == "compared"}
        id="comparison-result"
        class="mt-6 rounded-lg border border-[var(--paper-rule)] bg-[var(--paper-panel)] p-4"
      >
        <p class="font-bold">{choice_label(r.choice)}</p>
        <p id="comparison-agreement" class="mt-1 text-sm">{agreement_label(r.agreement)}</p>
        <p :if={r.note} id="comparison-note" class="mt-1 text-sm">
          <span class="font-bold">Note:</span> {r.note}
        </p>
        <div :if={r.winner_setup_version_id} class="mt-3">
          <.link
            id="next-round-winner"
            navigate={~p"/admin/play/conversations?next_round=#{r.id}"}
            class="inline-block rounded bg-[var(--paper-ink)] px-3 py-1.5 text-sm text-[var(--paper-bg)]"
          >
            Next round with the winner
          </.link>
        </div>
      </section>

      <div :if={r.status in ["ready", "compared"]} id="comparison" class="mt-6 space-y-3">
        <div
          :if={r.status == "compared"}
          id="comparison-details"
          class="mb-6 grid grid-cols-1 gap-6 md:grid-cols-2"
        >
          <.conversation_details
            :for={
              {side, label, conversation} <- [
                {"left", "Left", r.left_conversation},
                {"right", "Right", r.right_conversation}
              ]
            }
            id={"comparison-#{side}"}
            label={label}
            round={r}
            conversation={conversation}
          />
        </div>

        <div
          id="comparison-headings"
          class="hidden gap-3 md:grid md:grid-cols-[2rem_minmax(0,1fr)_minmax(0,1fr)_minmax(0,1fr)]"
        >
          <div></div>
          <h3 id="comparison-left-heading" class="font-serif text-lg font-bold">Left</h3>
          <h3 id="comparison-right-heading" class="font-serif text-lg font-bold">Right</h3>
          <h3 id="comparison-fact-check-heading" class="font-serif text-lg font-bold">Fact check</h3>
        </div>

        <ol id="comparison-rows" class="space-y-3">
          <li
            :for={{{left, right, flags}, number} <- Enum.with_index(Comparison.comparison_rows(r), 1)}
            id={"comparison-row-#{number}"}
            class="grid grid-cols-1 gap-2 border-b border-[var(--paper-rule)] pb-3 md:grid-cols-[2rem_minmax(0,1fr)_minmax(0,1fr)_minmax(0,1fr)] md:gap-3 md:border-0 md:pb-0"
          >
            <span class="pt-1 text-sm font-bold text-[var(--paper-muted)]" data-line-number>
              {number}
            </span>
            <.line_cell id={"comparison-row-#{number}-left"} label="Left" line={left} />
            <.line_cell id={"comparison-row-#{number}-right"} label="Right" line={right} />
            <.fact_check_cell id={"comparison-row-#{number}-fact-check"} flags={flags} />
          </li>
        </ol>
      </div>

      <.form
        :if={r.status == "ready"}
        for={@choice_form}
        id="choice-form"
        phx-change="change_note"
        class="mt-6 rounded-lg border border-[var(--paper-rule)] p-4"
      >
        <.input
          field={@choice_form[:note]}
          type="textarea"
          label="Optional note"
          placeholder="What stood out in these two conversations?"
        />
        <div class="mt-4 flex flex-col gap-2 sm:flex-row">
          <button
            type="button"
            id="pick-left"
            phx-click="choose"
            phx-value-pick="left"
            class="w-full rounded bg-[var(--paper-ink)] px-4 py-2 text-sm text-[var(--paper-bg)] sm:w-auto"
          >
            Left is more human and engaging
          </button>
          <button
            type="button"
            id="pick-right"
            phx-click="choose"
            phx-value-pick="right"
            class="w-full rounded bg-[var(--paper-ink)] px-4 py-2 text-sm text-[var(--paper-bg)] sm:w-auto"
          >
            Right is more human and engaging
          </button>
          <button
            type="button"
            id="pick-both-bad"
            phx-click="choose"
            phx-value-pick="both_bad"
            class="w-full rounded border border-[var(--paper-ink)] px-4 py-2 text-sm text-[var(--paper-ink)] sm:w-auto"
          >
            Both are bad
          </button>
        </div>
        <p class="mt-2 text-sm text-[var(--paper-muted)]">
          Your pick is final and reveals both setups.
        </p>
      </.form>
    </Layouts.admin>
    """
  end

  defp conversation_details(assigns) do
    ~H"""
    <section id={@id} class="min-w-0 rounded-lg border border-[var(--paper-rule)] p-4">
      <div class="flex items-center justify-between gap-2">
        <h3 class="font-serif text-lg font-bold">{@label}</h3>
        <span
          :if={winner?(@round, @conversation)}
          class="rounded bg-[var(--paper-ink)] px-2 py-0.5 text-xs font-bold text-[var(--paper-bg)]"
        >
          Winner
        </span>
      </div>

      <div class="mt-3 space-y-2 rounded bg-[var(--paper-panel)] p-3 text-sm wrap-anywhere">
        <p><span class="font-bold">Setup:</span> {version_name(@conversation)}</p>
        <div :for={side <- ["a", "b"]} class="border-t border-[var(--paper-rule)] pt-2">
          <p class="font-bold">{@conversation.setups[side]["name"]}</p>
          <p><span class="font-bold">Goal:</span> {@conversation.setups[side]["goal"]}</p>
          <p :if={@conversation.setups[side]["direction"] not in [nil, ""]}>
            <span class="font-bold">Direction:</span> {@conversation.setups[side]["direction"]}
          </p>
        </div>
        <div class="border-t border-[var(--paper-rule)] pt-2">
          <p><span class="font-bold">Automatic score:</span> {score_text(@conversation)}</p>
          <p :if={@conversation.judge_reason} class="text-[var(--paper-muted)]">
            {@conversation.judge_reason}
          </p>
          <p><span class="font-bold">Cost (USD):</span> {usd(@conversation.cost_micro_usd)}</p>
          <p id={"#{@id}-commit"}>
            <span class="font-bold">Code version:</span>
            <a
              :if={@conversation.git_sha}
              id={"#{@id}-commit-link"}
              href={Playtest.commit_url(@conversation.git_sha)}
              class="underline"
            >
              {Playtest.short_sha(@conversation.git_sha)}
            </a>
            <span :if={is_nil(@conversation.git_sha)}>unknown</span>
          </p>
          <.link
            navigate={~p"/admin/play/conversations/#{@conversation.id}"}
            class="mt-1 inline-block text-xs underline"
          >
            Open full conversation
          </.link>
        </div>
      </div>
    </section>
    """
  end

  defp fact_check_cell(assigns) do
    ~H"""
    <div id={@id} class="min-w-0">
      <div
        :if={@flags != []}
        class="h-full rounded border border-[var(--paper-rule)] p-3 wrap-anywhere"
      >
        <p class="mb-1 text-xs font-bold text-[var(--paper-muted)] md:hidden">Fact check</p>
        <p :for={flag <- @flags}>{flag}</p>
      </div>
    </div>
    """
  end

  defp line_cell(assigns) do
    ~H"""
    <div id={@id} class="min-w-0">
      <div :if={@line} class="h-full rounded border border-[var(--paper-rule)] p-3 wrap-anywhere">
        <p class="mb-1 text-xs font-bold text-[var(--paper-muted)] md:hidden">{@label}</p>
        <p class="text-sm font-bold">{@line["name"]}</p>
        <p class="whitespace-pre-wrap">{@line["text"]}</p>
      </div>
    </div>
    """
  end
end
