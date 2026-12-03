defmodule TalesForgeWeb.CreationLive do
  @moduledoc """
  Character creation at `/new/:adventure` and `/new/:adventure/:draft_id`
  (docs/ui-suggestions/2026-12-03-character-creation, slice 2c): the narrator prologue, then a conversation
  with the GM and the slip pinned beside it, on the play layout
  (`Layouts.play/1`). The talk is open. Each line first writes what it sets
  (`TalesForge.CharacterCreation.Turn`: the people, class, origin and name it
  names) as the player's parts, so the slip changes before the GM speaks. When
  the parts hold a name, a people, a class and an origin (`TalesForge.CharacterCreation.Parts.ready?/1`),
  whoever set them, "Begin the tale" appears but the quill stays open,
  so the player can keep adding clothing, personality and backstory, which the
  GM folds into the slip and the paragraph. Only the player ends the talk, with
  "Begin the tale", which makes the character with
  `TalesForge.CharacterCreation.Derive` and opens the game
  (`TalesForge.CharacterCreation.Begin`). After 24 lines the quill closes
  (a cost guard); when the tale is ready the page says it is full and Begin
  stays.

  Once the people, class and origin are set the slip shows the live stats and OCEAN, and the
  player can tweak them there (`TalesForgeWeb.CreationLive.Tweaks`): a stat
  point moved from one stat to another, or an OCEAN marker nudged one step.
  Not while the GM is thinking.

  The GM is the adapter in config `:creation_gm_adapter` (default: the live
  `TalesForge.CharacterCreation.Conversation.LLMAdapter`; tests use the canned
  stub). The old step-by-step form is `TalesForgeWeb.CreateCharacterLive`, now
  routed only in dev and test until slice 4 deletes it.

  `/new/:adventure` always starts a new, empty draft; when the player has an
  unfinished one it also shows "Continue where you left off", a link to
  `/new/:adventure/:draft_id`. The draft (`TalesForge.CharacterDrafts`) is
  created when the first line is stored, before the GM is asked, and the page
  moves to its id URL with `push_patch`; a reload or a failed answer keeps the
  player's last line. A draft that is missing, or another player's, is a 404.
  The GM runs in `start_async/3`. A conversation that ends without agreement
  (24 lines, or nothing usable) offers "Begin again", which starts a new draft
  and keeps the old one.
  """
  use TalesForgeWeb, :live_view

  alias TalesForge.CharacterCreation.{Conversation, Parts}
  alias TalesForge.CharacterDrafts.Term
  alias TalesForge.Game.Adventures
  alias TalesForgeWeb.CreationLive.Flow
  alias TalesForgeWeb.CreationLive.Page
  alias TalesForgeWeb.CreationLive.Tweaks
  alias TalesForgeWeb.CreationPrologue
  alias TalesForgeWeb.CreationResume
  alias TalesForgeWeb.CreationSlip

  defmodule DraftNotFound do
    @moduledoc "The draft in the URL is missing or another player's: a 404."
    defexception message: "creation draft not found", plug_status: 404
  end

  @impl true
  def mount(%{"adventure" => id} = params, _session, socket) do
    case Adventures.fetch(id) do
      {:ok, %Adventures{} = adventure} ->
        with :error <- Page.init(socket, adventure, params["draft_id"]), do: raise(DraftNotFound)

      :error ->
        {:ok, socket |> put_flash(:error, "Unknown adventure.") |> push_navigate(to: ~p"/")}
    end
  end

  # The first save moves the URL to the draft's id (`push_patch`); the page
  # already holds that draft, so there is nothing to load.
  @impl true
  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("turn_page", _params, socket), do: {:noreply, assign(socket, :stage, :talk)}

  def handle_event("toggle_slip", _params, socket),
    do: {:noreply, update(socket, :slip_open, &(not &1))}

  def handle_event("say", %{"line" => text}, %{assigns: %{thinking: false}} = socket),
    do: {:noreply, Flow.say(socket, text)}

  def handle_event("begin", _params, %{assigns: %{beginning: false, thinking: false}} = socket),
    do: {:noreply, Flow.begin(socket)}

  def handle_event("again", _params, %{assigns: %{thinking: false}} = socket),
    do: {:noreply, Flow.again(socket)}

  # The slip's tweaks, and anything else (ignored), go to `Tweaks`.
  def handle_event(event, params, socket), do: {:noreply, Tweaks.handle(event, params, socket)}

  @impl true
  def handle_async(:gm, {:ok, draft}, socket), do: {:noreply, Flow.answered(socket, draft)}

  def handle_async(:gm, {:exit, _reason}, socket), do: {:noreply, Flow.failed(socket)}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.play flash={@flash}>
      <CreationResume.continue_link adventure={@adventure} draft_id={@resume_id} />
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
          <article :if={Parts.ready?(@draft.parts)} id="creation-agreed" class="ms-creation-agreed">
            <p :if={Parts.value(@draft.parts, "paragraph")} class="play-label">The tale as agreed</p>
            <p :if={Parts.value(@draft.parts, "paragraph")} class="play-narrative-body">
              {Parts.value(@draft.parts, "paragraph")}
            </p>
            <button
              type="button"
              id="creation-begin"
              class="ms-creation-begin"
              phx-click="begin"
              disabled={@beginning or @thinking}
            >
              Begin the tale
            </button>
          </article>
          <p
            :if={Conversation.closed?(@conversation) and Parts.ready?(@draft.parts)}
            id="creation-full"
            class="ms-creation-note"
          >
            The page is full. Begin the tale when you are ready.
          </p>
          <div
            :if={Term.dead?(%{@draft | conversation: @conversation})}
            id="creation-closed"
            class="space-y-2"
          >
            <p class="ms-creation-note">The GM has heard all it will hear for now.</p>
            <button type="button" id="creation-again" class="ms-creation-begin" phx-click="again">
              Begin again
            </button>
          </div>
        </div>

        <CreationSlip.slip
          slip={@conversation.slip}
          open={@slip_open}
          sheet={@sheet}
          thinking={@thinking or @beginning}
          from={@stat_from}
          note={@tweak_note}
          range={@stat_range}
        />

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
