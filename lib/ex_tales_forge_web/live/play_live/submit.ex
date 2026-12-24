defmodule TalesForgeWeb.PlayLive.Submit do
  @moduledoc """
  The player's submit on the play page: stores the words as a job
  (`TalesForge.Game.start_submit/3`, #1053) so the page answers at once,
  tells the lost submit watchdog that the submit arrived (#672), and shows
  or drops the pending action. The result comes back over PubSub
  (`{:submit_resolved, result}`, or the turn and clarification events).
  """

  import Phoenix.Component, only: [assign: 3]

  import Phoenix.LiveView,
    only: [
      clear_flash: 2,
      push_event: 3,
      put_flash: 3,
      stream_insert: 3,
      stream_delete_by_dom_id: 3
    ]

  require Logger

  alias TalesForge.Game

  # The lost submit watchdog on the client waits for this push (#672).
  @doc """
  Logs the submit and pushes `submit_received` for the lost submit watchdog (#672).
  Clears the error of an earlier turn (#1093).
  """
  @spec arrived(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def arrived(socket) do
    Logger.info("play submit arrived session=#{socket.assigns.session.id}")
    socket |> clear_flash(:error) |> push_event("submit_received", %{})
  end

  @doc """
  Stores the player's words as a job and shows them as the pending action.
  `opts[:slash]` is true for a slash command that the chronicle plays directly.
  """
  @spec action(Phoenix.LiveView.Socket.t(), String.t(), keyword()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def action(socket, message, opts) do
    if String.trim(message) == "" and is_nil(opts[:option_id]) do
      {:noreply, submit_failed(socket, :empty_message)}
    else
      opts = Keyword.put(opts, :founder, socket.assigns[:admin_email])

      case Game.start_submit(socket.assigns.session.id, message, opts) do
        {:ok, {:started, pid}} ->
          # A task killed from outside ends with a visible failure (#1053).
          Process.monitor(pid)
          socket = assign(socket, :thinking, true)
          {:noreply, show_pending_action(socket, pending_action_text(socket, message, opts))}

        # Another submit or turn of the session still runs: keep the input disabled (#676).
        {:error, :turn_in_progress} ->
          {:noreply, assign(socket, :thinking, true)}
      end
    end
  end

  @doc "Shows a refused or crashed submit and unlocks the input."
  @spec submit_failed(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def submit_failed(socket, reason) do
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
  defp submit_error(_reason), do: "The moment slipped by. Say what you do again."

  # The player's action shows in the story as soon as the server takes it, so
  # it sits above the GM text that streams next. The entry has a fixed id;
  # the turn's own entries replace it when the turn completes, and it goes
  # away when the turn fails.
  @pending_action_id "pending-player"

  @doc "Shows the player's `text` as the pending action in the story."
  @spec show_pending_action(Phoenix.LiveView.Socket.t(), String.t()) ::
          Phoenix.LiveView.Socket.t()
  def show_pending_action(socket, ""), do: socket

  def show_pending_action(socket, text) do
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
