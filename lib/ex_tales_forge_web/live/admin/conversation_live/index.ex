defmodule TalesForgeWeb.AdminLive.ConversationLive.Index do
  @moduledoc false

  use TalesForgeWeb, :live_view

  alias TalesForge.Ops.Conversations
  alias TalesForgeWeb.AdminLive.ConversationLive.RoundPanel

  @impl true
  def mount(params, _session, socket) do
    if connected?(socket), do: Conversations.subscribe()
    {:ok, assign(socket, RoundPanel.mount_assigns(params))}
  end

  @impl true
  def handle_event("change", %{"conversation" => params}, socket) do
    {:noreply, assign(socket, single_state(socket, params))}
  end

  def handle_event("start", %{"conversation" => params}, socket) do
    case Conversations.start(params) do
      {:ok, conversation} ->
        {:noreply, push_navigate(socket, to: ~p"/admin/play/conversations/#{conversation.id}")}

      {:error, message} ->
        {:noreply, fail(socket, message, single_state(socket, params))}
    end
  end

  def handle_event("change_round", %{"round" => params}, socket) do
    {:noreply, assign(socket, round_state(socket, params))}
  end

  def handle_event("start_round", %{"round" => params}, socket) do
    case Conversations.start_round(params) do
      {:ok, round} ->
        {:noreply, push_navigate(socket, to: ~p"/admin/play/conversations/rounds/#{round.id}")}

      {:error, message} ->
        {:noreply, fail(socket, message, round_state(socket, params))}
    end
  end

  @impl true
  def handle_info({:conversation_updated, _id}, socket) do
    {:noreply, assign(socket, RoundPanel.load_data())}
  end

  defp single_state(socket, params),
    do: RoundPanel.single_form_state(params["adventure_id"], socket.assigns.adventure_id, params)

  defp round_state(socket, params),
    do: RoundPanel.build_state(params["adventure_id"], socket.assigns.round_adventure_id, params)

  defp fail(socket, message, state),
    do: socket |> put_flash(:error, message) |> assign(state) |> assign(RoundPanel.load_data())

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin socket={@socket} flash={@flash} active="conversations">
      <header>
        <h2 class="font-serif text-2xl font-bold text-[var(--paper-ink)]">Conversations</h2>
        <p class="text-sm text-[var(--paper-muted)]">
          Off-game conversations between two characters. Compare two setup versions blind, rank winners, and check judge agreement.
        </p>
      </header>

      <RoundPanel.panel
        adventures={@adventures}
        round_form={@round_form}
        round_characters={@round_characters}
        version_options={@version_options}
        agreement_counts={@agreement_counts}
        ranking={@ranking}
        rounds={@rounds}
      />

      <RoundPanel.single_section
        adventures={@adventures}
        characters={@characters}
        form={@form}
        conversations={@conversations}
      />
    </Layouts.admin>
    """
  end
end
