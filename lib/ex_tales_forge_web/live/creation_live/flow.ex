defmodule TalesForgeWeb.CreationLive.Flow do
  @moduledoc """
  What `TalesForgeWeb.CreationLive` does to its socket, one step per function:
  the starting assigns, the player's line, the GM's answer, "Begin the tale"
  and "Begin again".

  The starting assigns are in `TalesForgeWeb.CreationLive.Page`. The draft row
  is created with the first line (`keep/2`), and the page then moves to
  `/new/:adventure/:draft_id` with `push_patch`, so a reload resumes that
  draft.

  The player's line is saved with the draft before the GM is asked, so a
  reload or a failed answer keeps it. The GM runs in `start_async/3` under the
  name `:gm`; the LiveView hands the result to `answered/2` or `failed/1`.
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_navigate: 2, push_patch: 2, put_flash: 3, start_async: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.Begin
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterCreation.Conversation.LLMAdapter
  alias TalesForge.CharacterCreation.LiveSheet
  alias TalesForge.CharacterDrafts

  @new_draft_note "That draft was already used, so your talk continues as a new draft."

  @doc "Stores the player's line (if it is a line) and asks the GM in the background."
  @spec say(Socket.t(), String.t()) :: Socket.t()
  def say(socket, text) do
    case Conversation.player_says(socket.assigns.conversation, text) do
      {:ok, conversation} -> ask_gm(socket, conversation)
      {:error, _reason} -> socket
    end
  end

  defp ask_gm(socket, conversation) do
    socket = keep(socket, conversation)
    opts = [adapter: adapter(), draft_id: socket.assigns.draft_id]

    socket
    |> assign(:thinking, true)
    |> start_async(:gm, fn -> Conversation.answer(conversation, opts) end)
  end

  @doc "The GM's answer arrived."
  @spec answered(Socket.t(), Conversation.t()) :: Socket.t()
  def answered(socket, conversation),
    do: socket |> assign(:thinking, false) |> keep(conversation)

  @doc "The GM's task crashed: the fixed apology, and the player's line stays."
  @spec failed(Socket.t()) :: Socket.t()
  def failed(socket), do: answered(socket, Conversation.apologise(socket.assigns.conversation))

  @doc "Begin the tale: the session and the game page, or a flash."
  @spec begin(Socket.t()) :: Socket.t()
  def begin(socket) do
    %{owner: owner, draft_id: draft_id, draft: draft, adventure_name: title} = socket.assigns

    case Begin.run({owner, draft_id}, draft, title) do
      {:ok, session} ->
        socket |> assign(:beginning, true) |> push_navigate(to: ~p"/play/#{session.id}")

      {:error, _reason} ->
        put_flash(socket, :error, "Could not begin the tale. Please try again.")
    end
  end

  @doc """
  Begin again, only for a talk that ended without agreement: the page starts a
  new empty draft (the old row stays), so the next line makes a new row with its
  own id and spend cap.
  """
  @spec again(Socket.t()) :: Socket.t()
  def again(%{assigns: %{conversation: %Conversation{agreed: nil} = talk}} = socket) do
    if Conversation.closed?(talk), do: start_over(socket), else: socket
  end

  def again(socket), do: socket

  defp start_over(socket) do
    id = socket.assigns.adventure

    socket
    |> assign(:draft, CC.new(id))
    |> assign(:sheet, nil)
    |> assign(:draft_id, nil)
    |> assign(:conversation, Conversation.new(id))
    |> assign(:slip_open, false)
    |> push_patch(to: ~p"/new/#{id}", replace: true)
  end

  # The first save makes the row and moves the URL to it; later saves update it.
  # If the row is gone (the tale began in another tab), the draft goes into a new
  # row, the URL moves to it and the player is told.
  defp keep(socket, conversation) do
    %{owner: owner, draft_id: row} = socket.assigns
    draft = %{socket.assigns.draft | conversation: conversation}
    {:ok, id} = CharacterDrafts.save(owner, row, draft)

    socket
    |> assign(:draft, draft)
    |> assign(:sheet, LiveSheet.sheet(draft))
    |> assign(:conversation, conversation)
    |> assign(:draft_id, id)
    |> assign(:resume_id, nil)
    |> patch_to_row(row, id)
  end

  defp patch_to_row(socket, row, id) when is_binary(id) and row != id do
    socket = if row, do: put_flash(socket, :info, @new_draft_note), else: socket
    push_patch(socket, to: ~p"/new/#{socket.assigns.adventure}/#{id}", replace: true)
  end

  defp patch_to_row(socket, _row, _id), do: socket

  defp adapter, do: Application.get_env(:ex_tales_forge, :creation_gm_adapter, LLMAdapter)
end
