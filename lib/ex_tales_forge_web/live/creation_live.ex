defmodule TalesForgeWeb.CreationLive do
  @moduledoc """
  Character creation at `/new/:adventure` and `/new/:adventure/:draft_id`:
  the narrator prologue, then the page of direction A, "the page that writes
  itself" (docs/ui-suggestions/2026-12-03-character-creation-v2), on the play
  layout (`Layouts.play/1`).

  The page is the character, part by part (`TalesForgeWeb.CreationPage`,
  `TalesForge.Characters.Creation.Parts`). The talk with the GM, the quill and
  "Begin the tale" are `TalesForgeWeb.CreationMargin` and
  `TalesForgeWeb.CreationFoot`. Each line first writes
  what it sets (`TalesForge.Characters.Creation.Turn`) as the player's parts,
  then the GM answers in `start_async/3` and may fill parts that are still
  empty. The player can also change any part in place
  (`TalesForgeWeb.CreationLive.Edits`) and tweak the stats and scales
  (`TalesForgeWeb.CreationLive.Tweaks`), also while the GM is thinking: its
  answer keeps them. A line or Begin then waits for the answer
  (`TalesForgeWeb.CreationLive.Talk`). While the tale is beginning every
  event is ignored and logged (`TalesForgeWeb.CreationLive.Beginning`).

  Only "Begin the tale" ends the talk, once the parts are ready. One click
  makes the character with `TalesForge.Characters.Creation.Derive` and opens
  the game at once (`TalesForgeWeb.CreationLive.BeginTale`). A blank look,
  bearing or story gets the Elixir defaults; no model call waits (decision
  0103). There is no line cap: spend is
  guarded by the draft and day caps, and when a cap is hit the GM rests, the
  page stays editable and Begin still works.

  The GM is the adapter in config `:creation_gm_adapter` (default: the live
  `TalesForge.Characters.Creation.Conversation.LLMAdapter`; tests use the canned
  stub). `/new/:adventure` always starts a new, empty draft; when the player
  has an unfinished one it also shows "Continue where you left off". The draft
  (`TalesForge.Characters.Drafts`) is created when the first line or edit is
  stored, and the page moves to its id URL with `push_patch`. A draft that is
  missing, or another player's, is a 404.
  """
  use TalesForgeWeb, :public_live_view

  # A team member, an admitted X player or a reviewer (TalesForgeWeb.PlayerGate).
  on_mount {TalesForgeWeb.AdminLive.Hooks, :require_player}

  alias TalesForge.World.Adventures
  alias TalesForgeWeb.CreationFoot
  alias TalesForgeWeb.CreationLive.{Beginning, Edits, Page, Struck, Talk, Tweaks}
  alias TalesForgeWeb.{CreationMargin, CreationPage}
  alias TalesForgeWeb.CreationPlayAs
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
        TalesForgeWeb.CreationLive.Premade.not_on_shelf(socket)
    end
  end

  # The first save moves the URL to the draft's id (`push_patch`); the page
  # already holds that draft, so there is nothing to load.
  @impl true
  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("turn_page", _params, socket),
    do: {:noreply, socket |> assign(:stage, :talk) |> push_event("prologue_done", %{})}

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

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.play flash={@flash} class="ms-creation-room">
      <CreationPrologue.page :if={@stage == :prologue} prologue={@prologue}>
        <CreationResume.continue_link adventure={@adventure} draft_id={@resume_id} />
      </CreationPrologue.page>
      <.live_component
        :if={@stage == :prologue}
        module={CreationPlayAs}
        id="creation-play-as-prologue"
        premade={TalesForge.Characters.Premade.fetch(@adventure)}
        owner={@owner}
        adventure={@adventure}
        adventure_name={@adventure_name}
        beginning={@beginning}
      />
      <.talk :if={@stage == :talk} {assigns} />
    </Layouts.play>
    """
  end

  defp talk(assigns) do
    ~H"""
    <header class="ms-creation-bar">
      <.link navigate={~p"/"} class="ms-home-brand">Tales Forge</.link>
      <CreationResume.continue_link adventure={@adventure} draft_id={@resume_id} />
      <.link navigate={~p"/"} class="ms-creation-bar-link">Your tales</.link>
    </header>
    <div class="ms-creation-intro">
      <h1 class="ms-creation-room-head">{@adventure_name}</h1>
      <p class="ms-creation-ask">Who will you be?</p>
      <.live_component
        module={CreationPlayAs}
        id="creation-play-as"
        premade={TalesForge.Characters.Premade.fetch(@adventure)}
        owner={@owner}
        adventure={@adventure}
        adventure_name={@adventure_name}
        beginning={@beginning}
      />
    </div>

    <main id="creation" class="ms-creation">
      <div class="ms-creation-page">
        <CreationPage.page
          parts={@draft.parts}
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

        <div class="ms-creation-side">
          <CreationMargin.margin turns={@conversation.turns} />
          <CreationFoot.foot
            turns={@conversation.turns}
            parts={@draft.parts}
            thinking={@thinking}
            asked={@asked}
            line={@line}
            beginning={@beginning}
            begin_after={@begin_after}
          />
        </div>
      </div>
    </main>
    """
  end
end
