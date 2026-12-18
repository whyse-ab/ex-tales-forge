defmodule TalesForgeWeb.PlayLive do
  @moduledoc """
  The play page for one game session: shows the scene and turns, takes the player's action and follows turn progress over PubSub.
  Only the session's owner or a team member opens it (`TalesForge.Game.Tales.open!/2`); anyone else gets a 404.
  """

  use TalesForgeWeb, :public_live_view

  # A team member, an admitted X player or a reviewer (TalesForgeWeb.PlayerGate).
  on_mount {TalesForgeWeb.AdminLive.Hooks, :require_player}

  import TalesForgeWeb.PlayBookmarks, only: [bookmarks_panel: 1]
  import TalesForgeWeb.PlayComponents
  import TalesForgeWeb.PlaySheet

  alias TalesForge.Game
  alias TalesForge.Game.Tales
  alias TalesForge.Repo
  alias TalesForgeWeb.PlayLive.{BookmarkEvents, GmReveal, People, Said, SceneImage, Slash}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    if connected?(socket) do
      Game.subscribe(id)
    end

    session =
      id
      |> Tales.open!(socket.assigns.viewer)
      |> Repo.preload([:turns, :scenes])

    {:ok, _} = Game.ensure_scene(session)

    status = Game.scene_status(id)
    marks = BookmarkEvents.init(session.id)
    entries = session |> Game.transcript() |> BookmarkEvents.mark_entries(marks.marked)

    {:ok,
     socket
     |> assign(character_id: marks.character_id, bookmarks: marks.bookmarks)
     |> assign(
       page_title: session.name,
       session: session,
       connected: connected?(socket),
       thinking: false,
       gm_reveal: GmReveal.from_config(),
       scene_loading: status.needs_scene,
       scene_image_url: SceneImage.current(session),
       clarification: Game.pending_clarification(session.world_state),
       slash: Slash.init(session.id, marks.character_id)
     )
     |> People.assign(session.id)
     |> stream(:entries, entries, reset: true)}
  end

  @impl true
  # The NPC answers `/ask` (#899) and `/say` (#964) in a turn, so they go the usual way.
  def handle_event(
        "send_message",
        %{"message" => "/" <> _ = text},
        %{assigns: %{slash: %{}}} = socket
      ) do
    if Slash.turn?(text),
      do: submit_action(socket, text, []),
      else: {:noreply, Slash.submit(socket, text)}
  end

  def handle_event("send_message", %{"message" => message}, socket) do
    submit_action(socket, message, [])
  end

  def handle_event("slash_" <> _ = event, params, socket),
    do: {:noreply, Slash.event(socket, event, params)}

  # A picked option plays the player's words from when the question was asked
  # (stored with the pending clarification), not whatever is in the input box.
  def handle_event(
        "pick_clarification",
        %{"option_id" => option_id},
        %{assigns: %{clarification: %{"clarification_id" => clarification_id}}} = socket
      ),
      do: submit_action(socket, "", clarification_id: clarification_id, option_id: option_id)

  def handle_event("pick_clarification", _params, socket), do: {:noreply, socket}

  def handle_event("toggle_bookmark", %{"turn_id" => turn_id}, socket) do
    {:noreply, BookmarkEvents.toggle(socket, turn_id)}
  end

  def handle_event("jump_bookmark", %{"turn_id" => turn_id}, socket) do
    {:noreply, BookmarkEvents.jump(socket, turn_id)}
  end

  @impl true
  def handle_info({:scene_processing, _}, socket) do
    {:noreply, assign(socket, :scene_loading, true)}
  end

  def handle_info({:scene_completed, payload}, socket) do
    session =
      socket.assigns.session
      |> Map.put(:world_state, payload.world_state)
      |> refresh_scenes()

    {:noreply,
     socket
     |> assign(
       scene_loading: false,
       session: session,
       scene_image_url: payload.image_url
     )
     |> People.assign(session.id)
     |> append_entries(payload.entries)}
  end

  def handle_info({:scene_failed, {:spend_cap, kind}}, socket) do
    {:noreply,
     socket
     |> assign(:scene_loading, false)
     |> put_flash(:info, spend_cap_message(kind))}
  end

  def handle_info({:scene_failed, reason}, socket) do
    {:noreply,
     socket
     |> assign(:scene_loading, false)
     |> put_flash(:error, "Scene failed: #{reason}")}
  end

  def handle_info({:turn_processing, _}, socket) do
    {:noreply, assign(socket, :thinking, true)}
  end

  # The GM narration while it streams goes to the `.GmReveal` hook, which paces
  # it on the client (docs/design-gm-streaming.md). Each event has the whole
  # text so far, so a lost or doubled event does no harm. :reset (before a
  # JSON retry) sends empty text: the hook clears it and shows the dots.
  def handle_info({:turn_stream, {:text, text}}, socket) do
    {:noreply, socket |> assign(:thinking, true) |> push_event("gm_text", %{text: text})}
  end

  def handle_info({:turn_stream, :reset}, socket) do
    {:noreply, push_event(socket, "gm_text", %{text: ""})}
  end

  def handle_info({:clarification_needed, clarification}, socket) do
    {:noreply,
     socket
     |> assign(:thinking, false)
     |> drop_pending_action()
     |> assign(:clarification, clarification)}
  end

  def handle_info({:turn_completed, payload}, socket) do
    session =
      socket.assigns.session
      |> Map.put(:world_state, payload.world_state)
      |> Map.put(:status, Map.get(payload, :session_status, socket.assigns.session.status))

    socket =
      socket
      |> assign(:thinking, false)
      |> drop_pending_action()
      |> assign(:clarification, nil)
      |> assign(:session, session)
      |> People.assign(session.id)
      |> append_entries(payload.entries)
      |> maybe_start_scene_after_travel(payload, session)

    {:noreply, socket}
  end

  def handle_info({:turn_failed, {:spend_cap, kind}}, socket) do
    {:noreply,
     socket
     |> assign(:thinking, false)
     |> drop_pending_action()
     |> put_flash(:info, spend_cap_message(kind))}
  end

  def handle_info({:turn_failed, reason}, socket) do
    {:noreply,
     socket
     |> assign(:thinking, false)
     |> drop_pending_action()
     |> put_flash(:error, "Turn failed: #{reason}")}
  end

  def handle_info({:npc_initiative, payload}, socket) do
    entry = %{
      id: "npc-initiative-#{payload.npc_id}-#{payload.world_tick}",
      role: "npc",
      npc_name: People.heading(socket.assigns.strangers, payload),
      text: payload.text
    }

    {:noreply, append_entries(socket, [entry])}
  end

  @impl true
  def render(assigns) do
    # world_state is NOT NULL with default {}, so it is always a map.
    world = assigns.session.world_state
    character = Map.get(world, "character", %{})

    assigns =
      assign(assigns,
        location_name: Map.get(world, "location_name", "Unknown"),
        world_clock: Map.get(world, "world_clock", "—"),
        objective: Map.get(world, "objective"),
        character: character,
        present_npcs: present_npcs(world, assigns.cast, assigns.strangers),
        last_exchange: last_exchange(world),
        quick_stats: quick_stats(character),
        input_disabled: input_disabled?(assigns)
      )

    ~H"""
    <Layouts.play flash={@flash}>
      <.play_header
        session_id={@session.id}
        session_name={@session.name}
        world_clock={@world_clock}
        location_name={@location_name}
        quick_stats={@quick_stats}
        admin_email={@admin_email}
      />
      <.play_objective objective={@objective} />

      <%!-- Below lg the story panel fills the screen under the header (calc on
           dvh, so the phone toolbars do not cover the input), and the Scene,
           Character and Bookmarks tabs sit in a bottom sheet. From lg the play
           screen is one open book: the story on the left page, one tabbed page
           on the right, in the center, and the page does not scroll. --%>
      <div
        id="play-book"
        class="flex flex-none flex-col gap-3 px-2 py-2 sm:px-4 sm:py-3 lg:min-h-0 lg:flex-1 lg:flex-row lg:justify-center lg:overflow-hidden"
      >
        <div
          id="story-column"
          class="flex h-[calc(100dvh-5.5rem)] min-w-0 flex-none flex-col lg:h-auto lg:min-h-0 lg:flex-1"
        >
          <.narrative_panel
            streams={@streams}
            scene_loading={@scene_loading}
            thinking={@thinking}
            gm_reveal={@gm_reveal}
            clarification={@clarification}
            input_disabled={@input_disabled}
            session_status={@session.status}
            character_name={@character["name"]}
            slash={@slash}
          />
        </div>
        <.play_sheet>
          <:tab id="scene" label="Scene">
            <.visual_panel
              location_name={@location_name}
              scene_image_url={@scene_image_url}
              present_npcs={@present_npcs}
              last_exchange={@last_exchange}
            />
          </:tab>
          <:tab id="character" label="Character">
            <.state_panel character={@character} />
          </:tab>
          <:tab id="bookmarks" label="Bookmarks">
            <.bookmarks_panel bookmarks={@bookmarks} />
          </:tab>
        </.play_sheet>
      </div>
    </Layouts.play>
    """
  end

  # The input is off before the page connects, while a turn or scene runs, and
  # once the character is dead.
  defp input_disabled?(assigns) do
    not assigns.connected or assigns.thinking or assigns.scene_loading or
      session_dead?(assigns.session)
  end

  defp session_dead?(%{status: "dead"}), do: true

  defp session_dead?(session) do
    get_in(session.world_state || %{}, ["character", "vitality"]) == "dead"
  end

  defp maybe_start_scene_after_travel(socket, %{needs_scene: true}, session) do
    {:ok, _} = Game.ensure_scene(session.id)
    assign(socket, :scene_loading, true)
  end

  defp maybe_start_scene_after_travel(socket, _payload, _session), do: socket

  defp spend_cap_message(:session),
    do:
      "The Game Master lays down the dice: this session has used its AI budget, so the story pauses here. Your progress is saved."

  defp spend_cap_message(:day),
    do:
      "The Game Master is resting until tomorrow: today's AI budget is used up. Your progress is saved; come back after midnight (Swedish time)."

  defp submit_action(socket, message, opts) do
    session_id = socket.assigns.session.id
    socket = assign(socket, :thinking, true)

    opts = Keyword.put(opts, :founder, socket.assigns[:admin_email])

    case Game.submit_message(session_id, message, opts) do
      {:ok, %{status: :processing}} ->
        {:noreply, show_pending_action(socket, pending_action_text(socket, message, opts))}

      {:ok, %{status: :clarification}} ->
        {:noreply, assign(socket, :thinking, false)}

      {:ok, %{status: :chronicle, said: said}} ->
        {:noreply, socket |> assign(:thinking, false) |> Said.show(String.trim(message), said)}

      {:error, reason} ->
        {:noreply, submit_failed(socket, reason)}
    end
  end

  defp submit_failed(socket, reason) do
    socket
    |> assign(:thinking, false)
    |> drop_pending_action()
    |> forget_expired_question(reason)
    |> put_flash(flash_kind(reason), submit_error(reason))
  end

  # An empty submit is a hint, so it is an info toast, which closes itself
  # (Layouts.flash_group); the other failures are errors that stay.
  defp flash_kind(:empty_message), do: :info
  defp flash_kind(_reason), do: :error

  defp forget_expired_question(socket, :clarification_expired),
    do: assign(socket, :clarification, nil)

  defp forget_expired_question(socket, _reason), do: socket

  defp submit_error(:empty_message), do: "Say something first."
  defp submit_error(:clarification_expired), do: "That question has passed. Say what you do."
  defp submit_error(:needs_scene), do: "Wait for the GM to describe the scene before you act."
  defp submit_error(:dead), do: "You are dead."
  defp submit_error(_reason), do: "Could not process that action."

  # The player's action shows in the story as soon as the server takes it, so
  # it sits above the GM text that streams next. The entry has a fixed id;
  # the turn's own entries replace it when the turn completes, and it goes
  # away when the turn fails.
  @pending_action_id "pending-player"

  defp show_pending_action(socket, ""), do: socket

  defp show_pending_action(socket, text) do
    stream_insert(socket, :entries, %{id: @pending_action_id, role: "player", text: text})
  end

  # An option pick sends no text: it plays the words of the pending question.
  defp pending_action_text(socket, message, opts) do
    message
    |> String.trim()
    |> pending_text(socket.assigns.clarification, Keyword.get(opts, :clarification_id))
  end

  defp pending_text("", %{"clarification_id" => id} = pending, id) when not is_nil(id),
    do: String.trim(pending["player_text"] || pending["raw_action"] || "")

  defp pending_text(text, _pending, _id), do: text

  defp drop_pending_action(socket),
    do: stream_delete_by_dom_id(socket, :entries, "entries-" <> @pending_action_id)

  # The scene payload's character has its sheet from its row, which holds no
  # coins or inventory (#921). The goods come from the chronicle, as they do
  # when the page loads the session (#988).
  defp refresh_scenes(session),
    do: session |> Repo.preload(:scenes, force: true) |> Game.put_goods()

  defp append_entries(socket, entries), do: stream(socket, :entries, entries)
end
