defmodule TalesForgeWeb.AdminLive.ConversationLive.Show do
  @moduledoc false

  use TalesForgeWeb, :live_view

  alias TalesForge.Ops.Conversations
  alias TalesForge.Ops.Playtest

  @stop_reasons %{
    "talk_ended" => "A character ended the talk.",
    "line_limit" => "The line limit was reached.",
    "spend_cap" => "The daily spend cap was reached.",
    "error" => "The run failed."
  }

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    if connected?(socket), do: Conversations.subscribe()

    case Conversations.get(id) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "This conversation is not found.")
         |> push_navigate(to: ~p"/admin/play/conversations")}

      conversation ->
        {:ok,
         socket
         |> assign(:page_title, "Conversation")
         |> assign(:conversation, conversation)}
    end
  end

  @impl true
  def handle_info({:conversation_updated, id}, socket) do
    if id == socket.assigns.conversation.id do
      {:noreply, assign(socket, :conversation, Conversations.get(id))}
    else
      {:noreply, socket}
    end
  end

  defp stop_reason(nil), do: ""
  defp stop_reason(reason), do: Map.get(@stop_reasons, reason, reason)

  defp prompt_text(m), do: "=== #{m["role"]} ===\n#{m["content"]}"

  defp usd(micro_usd), do: :erlang.float_to_binary(to_float(micro_usd) / 1_000_000, decimals: 4)

  defp to_float(%Decimal{} = d), do: Decimal.to_float(d)
  defp to_float(n), do: n

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin socket={@socket} flash={@flash} active="conversations" page="Conversation">
      <% c = @conversation %>
      <header>
        <h2 class="font-serif text-2xl font-bold text-[var(--paper-ink)]">
          {c.setups["a"]["name"]} and {c.setups["b"]["name"]}
        </h2>
        <p class="text-sm text-[var(--paper-muted)]">{c.scenario["text"]}</p>
        <.link navigate={~p"/admin/play/conversations"} class="text-sm underline">
          All conversations
        </.link>
      </header>

      <dl id="conversation-status" class="mt-4 grid gap-2 text-sm sm:grid-cols-4">
        <div>
          <dt class="text-[var(--paper-muted)]">Status</dt><dd id="status">{c.status}</dd>
        </div>
        <div>
          <dt class="text-[var(--paper-muted)]">Stop reason</dt>
          <dd id="stop-reason">{stop_reason(c.stop_reason)}</dd>
        </div>
        <div>
          <dt class="text-[var(--paper-muted)]">Cost (USD)</dt>
          <dd id="cost">{usd(c.cost_micro_usd)}</dd>
        </div>
        <div>
          <dt class="text-[var(--paper-muted)]">Adventure</dt><dd>{c.adventure_id}</dd>
        </div>
        <div>
          <dt class="text-[var(--paper-muted)]">Code version</dt>
          <dd id="commit">
            <a
              :if={c.git_sha}
              id="commit-link"
              href={Playtest.commit_url(c.git_sha)}
              class="underline"
            >
              {Playtest.short_sha(c.git_sha)}
            </a>
            <span :if={is_nil(c.git_sha)}>unknown</span>
          </dd>
        </div>
      </dl>
      <p :if={c.error} id="conversation-error" class="mt-2 text-sm">Error: {c.error}</p>

      <section class="mt-6">
        <h3 class="font-serif text-lg font-bold">Lines</h3>
        <ol id="conversation-lines" class="mt-2 space-y-3">
          <li :for={line <- c.lines} class="rounded border border-[var(--paper-rule)] p-3">
            <p class="text-sm font-bold">{line["name"]}</p>
            <p class="whitespace-pre-wrap">{line["text"]}</p>
          </li>
        </ol>
      </section>

      <section class="mt-6 grid gap-4 sm:grid-cols-2">
        <div
          :for={side <- ["a", "b"]}
          id={"setup-#{side}"}
          class="rounded border border-[var(--paper-rule)] p-3"
        >
          <h3 class="font-serif text-lg font-bold">Starting setup: {c.setups[side]["name"]}</h3>
          <p class="mt-1 text-sm"><span class="font-bold">Goal:</span> {c.setups[side]["goal"]}</p>
          <p :if={c.setups[side]["direction"] not in [nil, ""]} class="mt-1 text-sm">
            <span class="font-bold">Direction:</span> {c.setups[side]["direction"]}
          </p>
          <pre class="mt-2 overflow-x-auto whitespace-pre-wrap text-xs">{Jason.encode!(c.setups[side]["data"], pretty: true)}</pre>
        </div>
      </section>

      <section class="mt-6">
        <h3 class="font-serif text-lg font-bold">Prompts</h3>
        <details :for={{prompt, n} <- Enum.with_index(c.prompts, 1)} id={"prompt-#{n}"} class="mt-2">
          <summary class="cursor-pointer text-sm">
            Prompt {n}: {c.setups[prompt["side"]]["name"]}
          </summary>
          <pre :for={m <- prompt["messages"]} class="mt-1 overflow-x-auto whitespace-pre-wrap text-xs">{prompt_text(m)}</pre>
        </details>
      </section>
    </Layouts.admin>
    """
  end
end
