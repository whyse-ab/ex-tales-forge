defmodule TalesForgeWeb.CreationLive.Flow do
  @moduledoc """
  What `TalesForgeWeb.CreationLive` does to its socket, one step per function:
  the starting assigns, the player's line, the GM's answer, "Begin the tale"
  and "Begin again".

  The player's line is saved with the draft before the GM is asked, so a
  reload or a failed answer keeps it. The GM runs in `start_async/3` under the
  name `:gm`; the LiveView hands the result to `answered/2` or `failed/1`.
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_navigate: 2, put_flash: 3, start_async: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.Begin
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterCreation.Conversation.LLMAdapter
  alias TalesForge.CharacterDrafts
  alias TalesForge.Game.Prologue

  @doc "The assigns of a new page for `adventure` (`title`): the saved draft, or a new one."
  @spec init(Socket.t(), String.t(), String.t()) :: Socket.t()
  def init(socket, adventure, title) do
    owner = socket.assigns[:admin_github_login] || socket.assigns[:admin_email]
    draft = (owner && CharacterDrafts.get(owner, adventure)) || CC.new(adventure)
    conversation = draft.conversation || Conversation.new(adventure)
    prologue = Prologue.fetch(adventure)

    socket
    |> assign(:page_title, "A new tale · #{title}")
    |> assign(:adventure, adventure)
    |> assign(:adventure_name, title)
    |> assign(:owner, owner)
    |> assign(:draft, draft)
    |> assign(:conversation, conversation)
    |> assign(:prologue, with({:ok, page} <- prologue, do: page, else: (:none -> nil)))
    |> assign(:stage, stage(prologue, conversation))
    |> assign(:slip_open, false)
    |> assign(:thinking, false)
    |> assign(:beginning, false)
  end

  # A new player reads the prologue first; one who is already talking does not.
  defp stage({:ok, _prologue}, %Conversation{player_turns: 0}), do: :prologue
  defp stage(_prologue, _conversation), do: :talk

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
    owner = socket.assigns.owner
    draft_id = owner && CharacterDrafts.id(owner, socket.assigns.adventure)
    opts = [adapter: adapter(), draft_id: draft_id]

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
    %{owner: owner, draft: draft, adventure_name: title} = socket.assigns

    case Begin.run(owner, draft, title) do
      {:ok, session} ->
        socket |> assign(:beginning, true) |> push_navigate(to: ~p"/play/#{session.id}")

      {:error, _reason} ->
        put_flash(socket, :error, "Could not begin the tale. Please try again.")
    end
  end

  @doc """
  Begin again, only for a talk that ended without agreement: the stored draft
  goes, so the next line starts a new draft id (and its own spend cap).
  """
  @spec again(Socket.t()) :: Socket.t()
  def again(%{assigns: %{conversation: %Conversation{agreed: nil} = talk}} = socket) do
    if Conversation.closed?(talk), do: start_over(socket), else: socket
  end

  def again(socket), do: socket

  defp start_over(socket) do
    %{owner: owner, adventure: id} = socket.assigns
    if owner, do: CharacterDrafts.delete(owner, id)

    socket
    |> assign(:draft, CC.new(id))
    |> assign(:conversation, Conversation.new(id))
    |> assign(:slip_open, false)
  end

  defp keep(socket, conversation) do
    draft = %{socket.assigns.draft | conversation: conversation}
    if socket.assigns.owner, do: CharacterDrafts.put(socket.assigns.owner, draft)
    socket |> assign(:draft, draft) |> assign(:conversation, conversation)
  end

  defp adapter, do: Application.get_env(:ex_tales_forge, :creation_gm_adapter, LLMAdapter)
end
