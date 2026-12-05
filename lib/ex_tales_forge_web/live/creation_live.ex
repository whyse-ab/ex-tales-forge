defmodule TalesForgeWeb.CreationLive do
  @moduledoc """
  Character creation at `/new/:adventure` and `/new/:adventure/:draft_id`:
  the narrator prologue, then the page of direction A, "the page that writes
  itself" (docs/ui-suggestions/2026-12-03-character-creation-v2), on the play
  layout (`Layouts.play/1`).

  The page is the character, part by part (`TalesForgeWeb.CreationPage`,
  `TalesForge.CharacterCreation.Parts`). The talk with the GM, the quill and
  "Begin the tale" are `TalesForgeWeb.CreationMargin` and
  `TalesForgeWeb.CreationFoot`. Each line first writes
  what it sets (`TalesForge.CharacterCreation.Turn`) as the player's parts,
  then the GM answers in `start_async/3` and may fill parts that are still
  empty. The player can also change any part in place
  (`TalesForgeWeb.CreationLive.Edits`) and tweak the stats and scales
  (`TalesForgeWeb.CreationLive.Tweaks`), also while the GM is thinking: its
  answer keeps them. A line or Begin then waits for the answer
  (`TalesForgeWeb.CreationLive.Talk`). While the tale is beginning every
  event is ignored and logged (`TalesForgeWeb.CreationLive.Beginning`).

  Only "Begin the tale" ends the talk, once the parts are ready. Its first click
  fills the text parts still blank, once, and shows them as the GM's
  suggestions (`TalesForgeWeb.CreationLive.FillOnBegin`); the next click makes
  the character with `TalesForge.CharacterCreation.Derive` and opens the game
  (`TalesForge.CharacterCreation.Begin`). There is no line cap: spend is
  guarded by the draft and day caps, and when a cap is hit the GM rests, the
  page stays editable and Begin still works.

  The GM is the adapter in config `:creation_gm_adapter` (default: the live
  `TalesForge.CharacterCreation.Conversation.LLMAdapter`; tests use the canned
  stub). `/new/:adventure` always starts a new, empty draft; when the player
  has an unfinished one it also shows "Continue where you left off". The draft
  (`TalesForge.CharacterDrafts`) is created when the first line or edit is
  stored, and the page moves to its id URL with `push_patch`. A draft that is
  missing, or another player's, is a 404.
  """
  use TalesForgeWeb, :public_live_view

  # A team member, an admitted X player or a reviewer (TalesForgeWeb.PlayerGate).
  on_mount {TalesForgeWeb.AdminLive.Hooks, :require_player}

  alias TalesForge.Game.Adventures
  alias TalesForgeWeb.CreationFoot
  alias TalesForgeWeb.CreationLive.{Beginning, Edits, FillOnBegin, Page, Struck, Talk, Tweaks}
  alias TalesForgeWeb.{CreationMargin, CreationPage}
  alias TalesForgeWeb.CreationPrologue
  alias TalesForgeWeb.CreationResume

  defmodule DraftNotFound do
    @moduledoc "The draft in the URL is missing or another player's: a 404."
    defexception message: "creation draft not found", plug_status: 404
  end

  @impl true
  def mount(%{"adventure" => id} = params, _session, socket) do
    case Adventures.fetch(id) do
      {:ok, %Adventures{} = adventure} ->
        case Page.init(socket, adventure, params["draft_id"]) do
          {:ok, socket} -> {:ok, socket |> Struck.clear() |> Talk.resume()}
          :error -> raise DraftNotFound
        end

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

  def handle_event(event, params, %{assigns: %{beginning: true}} = socket),
    do: {:noreply, Beginning.ignore(socket, event, params)}

  def handle_event(event, params, socket) when event in ~w(edit_part cancel_edit save_part),
    do: {:noreply, Edits.handle(event, params, socket)}

  def handle_event(event, params, socket) when event in ~w(line say begin),
    do: {:noreply, Talk.handle(event, params, socket)}

  # The sheet's tweaks, and anything else (ignored), go to `Tweaks`.
  def handle_event(event, params, socket), do: {:noreply, Tweaks.handle(event, params, socket)}

  @impl true
  def handle_async(:gm, {:ok, draft}, socket), do: {:noreply, Talk.answered(socket, draft)}

  def handle_async(:gm, {:exit, _reason}, socket), do: {:noreply, Talk.failed(socket)}

  def handle_async(:fill, {:ok, result}, socket),
    do: {:noreply, FillOnBegin.filled(socket, result)}

  def handle_async(:fill, {:exit, _reason}, socket),
    do: {:noreply, FillOnBegin.filled(socket, {:error, :crashed})}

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
        <span class="play-label text-[var(--paper-muted)]">Who will you be?</span>
      </div>
    </header>

    <main id="creation" class="ms-creation">
      <div class="ms-creation-page">
        <CreationPage.page
          parts={@draft.parts}
          declined={@draft.declined}
          struck={@struck}
          canon={@canon}
          talk={@conversation}
          editing={@editing}
          edit_text={@edit_text}
          locked={@beginning}
          sheet={@sheet}
          budget={@budget}
          parked={@parked}
          range={@stat_range}
        />

        <CreationMargin.margin turns={@conversation.turns} />
        <CreationFoot.foot
          turns={@conversation.turns}
          parts={@draft.parts}
          thinking={@thinking}
          asked={@asked}
          line={@line}
          beginning={@beginning}
          begin_after={@begin_after}
          fill={@fill}
          fill_note={@fill_note}
        />
      </div>
    </main>
    """
  end
end
