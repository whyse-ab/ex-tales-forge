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
  import TalesForgeWeb.PlayMap, only: [map_panel: 1, map_of: 2]
  import TalesForgeWeb.PlaySheet

  alias TalesForge.Game
  alias TalesForge.Game.Tales
  alias TalesForge.Repo

  alias TalesForgeWeb.PlayLive.{
    BookmarkEvents,
    GmReveal,
    People,
    SceneImage,
    Slash,
    Submit,
    SubmitResult
  }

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
    # A reload while a submit or a turn runs keeps the input disabled until it ends (#676, #1053).
    # Interrupted work writes its failure line into the story, so read this first.
    pending = Game.pending_submit(session.id)
    marks = BookmarkEvents.init(session.id)
    entries = session |> Game.transcript() |> BookmarkEvents.mark_entries(marks.marked)

    {:ok,
     socket
     |> assign(character_id: marks.character_id, bookmarks: marks.bookmarks)
     |> assign(
       page_title: session.name,
       session: session,
       connected: connected?(socket),
       thinking: match?({:running, _text}, pending) or Game.turn_unfinished?(session.id),
       gm_reveal: GmReveal.from_config(),
       scene_loading: status.needs_scene,
       scene_image_url: SceneImage.current(session),
       clarification: Game.pending_clarification(session.world_state),
       slash: Slash.init(session.id, marks.character_id)
     )
     |> People.assign(session.id)
     |> assign(:memories, Game.memories(session))
     |> stream(:entries, entries, reset: true)
     |> show_running_action(pending)}
  end

  defp show_running_action(socket, {:running, text}), do: Submit.show_pending_action(socket, text)
  defp show_running_action(socket, _none_or_interrupted), do: socket

  @impl true
  # The NPC answers `/ask` (#899) and `/say` (#964) in a turn, so they go the usual way.
  def handle_event(
        "send_message",
        %{"message" => "/" <> _ = text},
        %{assigns: %{slash: %{}}} = socket
      ) do
    socket = Submit.arrived(socket)

    if Slash.turn?(text) do
      Submit.action(socket, text, [])
    else
      {:noreply, replied} = Submit.action(socket, text, slash: true)
      {:noreply, push_event(replied, "slash_fill", %{text: ""})}
    end
  end

  def handle_event("send_message", %{"message" => message}, socket) do
    socket
    |> Submit.arrived()
    |> Submit.action(message, [])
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
      do:
        socket
        |> Submit.arrived()
        |> Submit.action("", clarification_id: clarification_id, option_id: option_id)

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
       scene_image_url: payload.image_url || SceneImage.current(session)
     )
     |> People.assign(session.id)
     |> assign(:memories, Game.memories(session))
     |> append_entries(payload.entries)}
  end

  def handle_info({:scene_failed, {:spend_cap, kind}}, socket),
    do: {:noreply, scene_failed(socket, :info, spend_cap_message(kind))}

  def handle_info({:scene_failed, reason}, socket),
    do: {:noreply, scene_failed(socket, :error, "Scene failed: #{reason}")}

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
     |> Submit.drop_pending_action()
     |> assign(:clarification, clarification)}
  end

  def handle_info({:turn_completed, payload}, socket) do
    session =
      socket.assigns.session
      |> Map.put(:world_state, payload.world_state)
      |> Map.put(:status, Map.get(payload, :session_status, socket.assigns.session.status))

    socket =
      socket
      |> assign(thinking: false, clarification: nil)
      |> clear_flash(:error)
      |> Submit.drop_pending_action()
      |> assign(session: session, scene_image_url: SceneImage.current(session))
      |> People.assign(session.id)
      |> assign(:memories, Game.memories(session))
      |> append_entries(payload.entries)
      |> maybe_start_scene_after_travel(payload, session)

    {:noreply, socket}
  end

  def handle_info({:turn_failed, reason}, socket),
    do: {:noreply, turn_failed(socket, failed_message(reason))}

  def handle_info({:submit_resolved, result}, socket),
    do: {:noreply, SubmitResult.resolved(socket, result)}

  # The submit task died without finishing (#1053): show its failure line.
  def handle_info({:DOWN, _ref, :process, _pid, reason}, socket) when reason != :normal,
    do: {:noreply, SubmitResult.interrupted(socket)}

  def handle_info({:DOWN, _ref, :process, _pid, _normal}, socket), do: {:noreply, socket}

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
           Character, Bookmarks and Map tabs sit in a bottom sheet. From lg the play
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
            <.state_panel
              character={@character}
              memories={@memories}
            />
          </:tab>
          <:tab id="bookmarks" label="Bookmarks">
            <.bookmarks_panel bookmarks={@bookmarks} />
          </:tab>
          <:tab id="map" label="Map">
            <.map_panel map={map_of(@session.world_state, @present_npcs)} />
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

  defp turn_failed(socket, {kind, message}) do
    socket
    |> assign(:thinking, false)
    |> Submit.drop_pending_action()
    |> put_flash(kind, message)
  end

  # A player sentence for a failed turn, never the raw reason (#1093).
  defp failed_message({:spend_cap, kind}), do: {:info, spend_cap_message(kind)}

  defp failed_message(:chronicle_moved),
    do: {:error, "The world moved on while you acted. Please try again."}

  defp failed_message(_reason),
    do: {:error, "Something went wrong with that turn. Please try again."}

  defp scene_failed(socket, kind, message) do
    socket
    |> assign(:scene_loading, false)
    |> put_flash(kind, message)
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

  # The scene payload's character has its sheet from its row, which holds no
  # coins or inventory (#921). The goods come from the chronicle, as they do
  # when the page loads the session (#988).
  defp refresh_scenes(session),
    do: session |> Repo.preload(:scenes, force: true) |> Game.put_goods()

  defp append_entries(socket, entries), do: stream(socket, :entries, entries)
end
