defmodule TalesForgeWeb.PlayLive.Submit do
  @moduledoc """
  The player's submit on the play page: sends the words to the turn
  (`TalesForge.Game.submit_message/3`), tells the lost submit watchdog that
  the submit arrived (#672), and shows or drops the pending action.
  """

  import Phoenix.Component, only: [assign: 3]

  import Phoenix.LiveView,
    only: [push_event: 3, put_flash: 3, stream_insert: 3, stream_delete_by_dom_id: 3]

  require Logger

  alias TalesForge.Game
  alias TalesForgeWeb.PlayLive.Said

  # The lost submit watchdog on the client waits for this push (#672).
  @doc "Logs the submit and pushes `submit_received` for the lost submit watchdog (#672)."
  @spec arrived(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def arrived(socket) do
    Logger.info("play submit arrived session=#{socket.assigns.session.id}")
    push_event(socket, "submit_received", %{})
  end

  @doc "Sends the player's words to the turn and updates the page from the result."
  @spec action(Phoenix.LiveView.Socket.t(), String.t(), keyword()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def action(socket, message, opts) do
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

      # Another turn of the session still runs: keep the input disabled (#676).
      {:error, :turn_in_progress} ->
        {:noreply, socket}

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

  @doc "Removes the pending player action from the story."
  @spec drop_pending_action(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def drop_pending_action(socket),
    do: stream_delete_by_dom_id(socket, :entries, "entries-" <> @pending_action_id)
end
