defmodule TalesForgeWeb.CreationLive do
  @moduledoc """
  The new character creation flow (docs/ui-suggestions/2026-12-03-character-
  creation, slice 2b): the narrator prologue, then a conversation with the GM
  and the slip pinned beside it, on the play layout (`Layouts.play/1`).

  This is a preview. It is routed only where config `:creation_preview_routes`
  is true (dev and test, see `TalesForgeWeb.Router`); `/new/:adventure` is
  still `TalesForgeWeb.CreateCharacterLive`. The GM is the adapter in config
  `:creation_gm_adapter` (default: canned turns, no model).

  The draft (`TalesForge.CharacterDrafts`) is saved when the player's line is
  stored, before the GM is asked, so a reload or a failed answer keeps the
  player's last line. The GM runs in `start_async/3`, so a live model needs no
  change here. Beginning the tale and the sealed page come in a later slice.
  """
  use TalesForgeWeb, :live_view

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterCreation.Conversation.StubAdapter
  alias TalesForge.CharacterDrafts
  alias TalesForge.Game.Adventures
  alias TalesForge.Game.Prologue
  alias TalesForgeWeb.CreationPrologue
  alias TalesForgeWeb.CreationSlip

  @impl true
  def mount(%{"adventure" => id}, _session, socket) do
    case Adventures.fetch(id) do
      {:ok, %Adventures{title: title}} ->
        {:ok, assign_creation(socket, id, title)}

      :error ->
        {:ok, socket |> put_flash(:error, "Unknown adventure.") |> push_navigate(to: ~p"/")}
    end
  end

  defp assign_creation(socket, id, title) do
    owner = socket.assigns[:admin_github_login] || socket.assigns[:admin_email]
    draft = (owner && CharacterDrafts.get(owner, id)) || CC.new(id)
    conversation = draft.conversation || Conversation.new(id)

    socket
    |> assign(:page_title, "A new tale · #{title}")
    |> assign(:adventure, id)
    |> assign(:adventure_name, title)
    |> assign(:owner, owner)
    |> assign(:draft, draft)
    |> assign(:conversation, conversation)
    |> assign(:prologue, prologue(id))
    |> assign(:stage, stage(id, conversation))
    |> assign(:slip_open, false)
    |> assign(:thinking, false)
  end

  # A new player reads the prologue first; one who is already talking does not.
  defp stage(id, %Conversation{player_turns: 0}),
    do: if(Prologue.fetch(id) == :none, do: :talk, else: :prologue)

  defp stage(_id, _conversation), do: :talk

  defp prologue(id) do
    case Prologue.fetch(id) do
      {:ok, prologue} -> prologue
      :none -> nil
    end
  end

  @impl true
  def handle_event("turn_page", _params, socket), do: {:noreply, assign(socket, :stage, :talk)}

  def handle_event("toggle_slip", _params, socket),
    do: {:noreply, update(socket, :slip_open, &(not &1))}

  def handle_event("say", %{"line" => text}, %{assigns: %{thinking: false}} = socket) do
    case Conversation.player_says(socket.assigns.conversation, text) do
      {:ok, conversation} -> {:noreply, ask_gm(socket, conversation)}
      {:error, _reason} -> {:noreply, socket}
    end
  end

  def handle_event("say", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_async(:gm, {:ok, conversation}, socket),
    do: {:noreply, socket |> assign(:thinking, false) |> keep(conversation)}

  def handle_async(:gm, {:exit, _reason}, socket) do
    conversation = Conversation.apologise(socket.assigns.conversation)
    {:noreply, socket |> assign(:thinking, false) |> keep(conversation)}
  end

  # Saves the player's line first, then asks the GM in the background.
  defp ask_gm(socket, conversation) do
    socket = keep(socket, conversation)
    owner = socket.assigns.owner
    draft_id = owner && CharacterDrafts.id(owner, socket.assigns.adventure)
    opts = [adapter: adapter(), draft_id: draft_id]

    socket
    |> assign(:thinking, true)
    |> start_async(:gm, fn -> Conversation.answer(conversation, opts) end)
  end

  defp keep(socket, conversation) do
    draft = %{socket.assigns.draft | conversation: conversation}
    if socket.assigns.owner, do: CharacterDrafts.put(socket.assigns.owner, draft)
    assign(socket, draft: draft, conversation: conversation)
  end

  defp adapter, do: Application.get_env(:ex_tales_forge, :creation_gm_adapter, StubAdapter)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.play flash={@flash}>
      <CreationPrologue.page :if={@stage == :prologue} prologue={@prologue} />
      <.talk :if={@stage == :talk} {assigns} />
    </Layouts.play>
    """
  end

  defp talk(assigns) do
    ~H"""
    <header class="play-header shrink-0 px-3 py-1.5 sm:px-6 sm:py-3">
      <div class="flex flex-wrap items-center justify-between gap-x-3 gap-y-0.5">
        <div class="flex min-w-0 items-center gap-3 sm:gap-4">
          <.link
            navigate={~p"/"}
            class="play-label shrink-0 text-[var(--paper-accent)] hover:underline"
          >
            Tales Forge
          </.link>
          <h1 class="truncate font-serif text-base font-semibold sm:text-lg text-[var(--paper-ink)]">
            {@adventure_name}
          </h1>
        </div>
        <span class="play-label text-[var(--paper-muted)]">A new tale</span>
      </div>
    </header>

    <main id="creation" class="ms-creation">
      <div class="play-panel ms-creation-page">
        <div id="creation-story" class="ms-creation-story" phx-hook="StoryScroll">
          <div :for={{role, text} <- @conversation.turns} data-ms-role={role} class="space-y-1">
            <p class="play-label">{heading(role)}</p>
            <div><span class="play-narrative-body whitespace-pre-wrap">{text}</span></div>
          </div>
          <p :if={@thinking} id="creation-thinking" class="ms-creation-note" role="status">
            The GM is listening…
          </p>
          <article :if={@conversation.agreed} id="creation-agreed" class="ms-creation-agreed">
            <p class="play-label">The tale as agreed</p>
            <p class="play-narrative-body">{@conversation.agreed.paragraph}</p>
          </article>
          <p
            :if={Conversation.closed?(@conversation) and is_nil(@conversation.agreed)}
            id="creation-closed"
            class="ms-creation-note"
          >
            The GM has heard all it will hear for now.
          </p>
        </div>

        <CreationSlip.slip slip={@conversation.slip} open={@slip_open} />

        <.form for={%{}} id="creation-form" phx-submit="say" class="ms-creation-quill">
          <input
            type="text"
            name="line"
            id="creation-line"
            autocomplete="off"
            maxlength="500"
            aria-label="Tell the GM"
            placeholder="Tell the GM who you are…"
            disabled={@thinking or Conversation.closed?(@conversation)}
          />
          <button
            type="submit"
            id="creation-write"
            disabled={@thinking or Conversation.closed?(@conversation)}
          >
            Write
          </button>
        </.form>
      </div>
    </main>
    """
  end

  defp heading(:gm), do: "Game Master"
  defp heading(:player), do: "You said"
end
