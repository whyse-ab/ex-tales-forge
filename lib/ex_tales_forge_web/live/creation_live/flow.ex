defmodule TalesForgeWeb.CreationLive.Flow do
  @moduledoc """
  What `TalesForgeWeb.CreationLive` does to its socket, one step per function:
  the starting assigns, the player's line, the GM's answer, "Begin the tale"
  and "Begin again".

  The starting assigns are in `TalesForgeWeb.CreationLive.Page`. The draft row
  is created with the first line (`TalesForgeWeb.CreationLive.Keep`), and the
  page then moves to `/new/:adventure/:draft_id` with `push_patch`, so a reload
  resumes that draft.

  The player's line is saved with the draft before the GM is asked, so a
  reload or a failed answer keeps it. The GM runs in `start_async/3` under the
  name `:gm`; the LiveView hands the result to `answered/2` or `failed/1`.
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_navigate: 2, push_patch: 2, put_flash: 3, start_async: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.{Begin, Turn}
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterCreation.Conversation.LLMAdapter
  alias TalesForge.CharacterDrafts.Term
  alias TalesForgeWeb.CreationLive.{Keep, Tweaks}

  @doc """
  Stores the player's line (if it is a line) with what it sets on the slip,
  and asks the GM in the background.
  """
  @spec say(Socket.t(), String.t()) :: Socket.t()
  def say(socket, text) do
    case Turn.said(%{socket.assigns.draft | conversation: socket.assigns.conversation}, text) do
      {:ok, draft} -> ask_gm(Keep.store(socket, draft))
      {:error, _reason} -> socket
    end
  end

  defp ask_gm(socket) do
    draft = socket.assigns.draft
    opts = [adapter: adapter(), draft_id: socket.assigns.draft_id]

    socket
    |> assign(:thinking, true)
    |> start_async(:gm, fn -> Turn.answer(draft, opts) end)
  end

  @doc "The GM's answer arrived: the draft after the turn."
  @spec answered(Socket.t(), map()) :: Socket.t()
  def answered(socket, draft),
    do: socket |> assign(:thinking, false) |> Keep.store(draft)

  @doc "The GM's task crashed: the fixed apology, and the player's line stays."
  @spec failed(Socket.t()) :: Socket.t()
  def failed(socket) do
    talk = Conversation.apologise(socket.assigns.conversation)
    answered(socket, %{socket.assigns.draft | conversation: talk})
  end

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
  Begin again, only for a talk that closed before it could begin: the page
  starts a new empty draft (the old row stays), so the next line makes a new
  row with its own id and spend cap.
  """
  @spec again(Socket.t()) :: Socket.t()
  def again(socket) do
    if Term.dead?(%{socket.assigns.draft | conversation: socket.assigns.conversation}),
      do: start_over(socket),
      else: socket
  end

  defp start_over(socket) do
    id = socket.assigns.adventure

    socket
    |> assign(:draft, CC.new(id))
    |> assign(:sheet, nil)
    |> Tweaks.reset()
    |> assign(:draft_id, nil)
    |> assign(:conversation, Conversation.new(id))
    |> assign(:slip_open, false)
    |> push_patch(to: ~p"/new/#{id}", replace: true)
  end

  defp adapter, do: Application.get_env(:ex_tales_forge, :creation_gm_adapter, LLMAdapter)
end
