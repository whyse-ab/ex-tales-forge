defmodule TalesForgeWeb.AdminLive.ConversationLive.Index do
  @moduledoc false

  use TalesForgeWeb, :live_view

  alias TalesForge.Ops.Conversations

  @impl true
  def mount(_params, _session, socket) do
    adventures = Conversations.adventures()
    adventure_id = adventures |> List.first(%{id: nil}) |> Map.get(:id)

    if connected?(socket), do: Conversations.subscribe()

    {:ok,
     socket
     |> assign(:page_title, "Conversations")
     |> assign(:adventures, adventures)
     |> assign_form(adventure_id, %{})
     |> load_conversations()}
  end

  @impl true
  def handle_event("change", %{"conversation" => params}, socket) do
    {:noreply, assign_form(socket, params["adventure_id"], params)}
  end

  def handle_event("start", %{"conversation" => params}, socket) do
    case Conversations.start(params) do
      {:ok, conversation} ->
        {:noreply, push_navigate(socket, to: ~p"/admin/play/conversations/#{conversation.id}")}

      {:error, message} ->
        {:noreply,
         socket
         |> put_flash(:error, message)
         |> assign_form(params["adventure_id"], params)
         |> load_conversations()}
    end
  end

  @impl true
  def handle_info({:conversation_updated, _id}, socket) do
    {:noreply, load_conversations(socket)}
  end

  defp assign_form(socket, adventure_id, params) do
    characters = if adventure_id, do: Conversations.characters(adventure_id), else: []
    same_adventure? = params["adventure_id"] == socket.assigns[:adventure_id]

    form =
      %{
        "adventure_id" => adventure_id,
        "character_a" => if(same_adventure?, do: params["character_a"], else: nil),
        "character_b" => if(same_adventure?, do: params["character_b"], else: nil),
        "goal_a" => if(same_adventure?, do: params["goal_a"], else: nil),
        "goal_b" => if(same_adventure?, do: params["goal_b"], else: nil)
      }

    socket
    |> assign(:adventure_id, adventure_id)
    |> assign(:characters, characters)
    |> assign(:form, to_form(form, as: :conversation))
  end

  defp load_conversations(socket), do: assign(socket, :conversations, Conversations.list())

  defp goal_placeholder(characters, id) do
    case Enum.find(characters, &(&1.id == id)) do
      nil -> "The character's first concern"
      character -> Conversations.default_goal(character)
    end
  end

  defp character_names(conversation) do
    "#{conversation.setups["a"]["name"]} and #{conversation.setups["b"]["name"]}"
  end

  defp usd(micro_usd), do: :erlang.float_to_binary(to_float(micro_usd) / 1_000_000, decimals: 4)

  defp to_float(%Decimal{} = d), do: Decimal.to_float(d)
  defp to_float(n), do: n

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin socket={@socket} flash={@flash} active="conversations">
      <header>
        <h2 class="font-serif text-2xl font-bold text-[var(--paper-ink)]">Conversations</h2>
        <p class="text-sm text-[var(--paper-muted)]">
          Off-game conversations between two characters. Each character speaks in turn and tries to reach its goal.
        </p>
      </header>

      <.form
        for={@form}
        id="conversation-form"
        phx-change="change"
        phx-submit="start"
        class="mt-6 grid gap-4 rounded-lg border border-[var(--paper-rule)] p-4 sm:grid-cols-2"
      >
        <div class="sm:col-span-2">
          <.input
            field={@form[:adventure_id]}
            type="select"
            label="Adventure"
            options={Enum.map(@adventures, &{&1.title, &1.id})}
          />
        </div>
        <div>
          <.input
            field={@form[:character_a]}
            type="select"
            label="First character"
            prompt="Pick a character"
            options={Enum.map(@characters, &{&1.name, &1.id})}
          />
          <.input
            field={@form[:goal_a]}
            type="textarea"
            label="Goal of the first character"
            placeholder={goal_placeholder(@characters, @form[:character_a].value)}
          />
        </div>
        <div>
          <.input
            field={@form[:character_b]}
            type="select"
            label="Second character"
            prompt="Pick a character"
            options={Enum.map(@characters, &{&1.name, &1.id})}
          />
          <.input
            field={@form[:goal_b]}
            type="textarea"
            label="Goal of the second character"
            placeholder={goal_placeholder(@characters, @form[:character_b].value)}
          />
        </div>
        <div class="sm:col-span-2">
          <button
            type="submit"
            id="start-conversation"
            class="rounded bg-[var(--paper-ink)] px-3 py-1 text-sm text-[var(--paper)]"
          >
            Start conversation
          </button>
        </div>
      </.form>

      <div class="mt-6 overflow-x-auto rounded-lg border border-[var(--paper-rule)]">
        <table id="conversations" class="min-w-full divide-y divide-[var(--paper-rule)] text-sm">
          <thead class="bg-[var(--paper-panel)] text-left text-[var(--paper-muted)]">
            <tr>
              <th class="px-4 py-2">Started</th>
              <th class="px-4 py-2">Adventure</th>
              <th class="px-4 py-2">Characters</th>
              <th class="px-4 py-2">Status</th>
              <th class="px-4 py-2">Stop reason</th>
              <th class="px-4 py-2">Lines</th>
              <th class="px-4 py-2">Cost (USD)</th>
            </tr>
          </thead>
          <tbody class="divide-y divide-[var(--paper-rule)]">
            <tr :for={c <- @conversations} id={"conversation-#{c.id}"}>
              <td class="px-4 py-2">
                <.link navigate={~p"/admin/play/conversations/#{c.id}"} class="underline">
                  {Calendar.strftime(c.inserted_at, "%Y-%m-%d %H:%M")}
                </.link>
              </td>
              <td class="px-4 py-2">{c.adventure_id}</td>
              <td class="px-4 py-2">{character_names(c)}</td>
              <td class="px-4 py-2">{c.status}</td>
              <td class="px-4 py-2">{c.stop_reason}</td>
              <td class="px-4 py-2">{length(c.lines)}</td>
              <td class="px-4 py-2">{usd(c.cost_micro_usd)}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </Layouts.admin>
    """
  end
end
