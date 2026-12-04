defmodule TalesForgeWeb.CreationLive.Page do
  @moduledoc """
  The starting assigns of `TalesForgeWeb.CreationLive`.

  `/new/:adventure` is always a new, empty draft; no row is made by the visit.
  If the player already has an unfinished draft, `:resume_id` is its id and the
  page offers "Continue where you left off". `/new/:adventure/:draft_id` holds
  that stored draft instead, and fails with `:error` when the player has no
  such draft for the adventure (the LiveView turns that into a 404).
  """
  import Phoenix.Component, only: [assign: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterDrafts
  alias TalesForge.Game.Adventures
  alias TalesForge.Game.Prologue
  alias TalesForge.Game.WorldCanon
  alias TalesForgeWeb.CreationLive.{Tweaks, Unsaved}

  @doc "The assigns of the page for `adventure`, with the draft of `draft_id` when it is set."
  @spec init(Socket.t(), Adventures.t(), String.t() | nil) :: {:ok, Socket.t()} | :error
  def init(socket, %Adventures{id: id} = adventure, draft_id) do
    owner = socket.assigns[:admin_github_login] || socket.assigns[:admin_email]

    with {:ok, draft_id, {draft, saved_at}, resume_id} <- load(owner, id, draft_id) do
      socket =
        socket
        |> assign(:owner, owner)
        |> assign(:draft_id, draft_id)
        |> assign(:saved_at, saved_at)
        |> assign(:resume_id, resume_id)

      {:ok, assign_draft(socket, adventure, draft)}
    end
  end

  defp load(owner, adventure, nil) do
    resume = owner && CharacterDrafts.latest(owner, adventure)
    {:ok, nil, {CC.new(adventure), nil}, resume && elem(resume, 0)}
  end

  defp load(nil, _adventure, _draft_id), do: :error

  defp load(owner, adventure, draft_id) do
    with {:ok, draft, at} <- CharacterDrafts.fetch_stamped(owner, draft_id, adventure),
         do: {:ok, draft_id, {draft, at}, nil}
  end

  defp assign_draft(socket, %Adventures{id: id, title: title}, draft) do
    conversation = draft.conversation || Conversation.new(id)
    prologue = Prologue.fetch(id)

    socket
    |> assign(:page_title, "A new tale · #{title}")
    |> assign(:adventure, id)
    |> assign(:adventure_name, title)
    |> assign(:draft, draft)
    |> Tweaks.init(draft)
    |> assign(:conversation, conversation)
    |> assign(:prologue, with({:ok, page} <- prologue, do: page, else: (:none -> nil)))
    |> assign(:stage, stage(prologue, conversation))
    |> assign(:canon, WorldCanon.load(id))
    |> Unsaved.open(nil, nil)
    |> assign(:thinking, false)
    |> assign(:asked, 0)
    |> assign(:line, "")
    |> assign(:beginning, false)
    |> assign(:begin_after, false)
    |> assign(:fill, nil)
    |> assign(:fill_note, nil)
  end

  # A new player reads the prologue first; one who is already talking does not.
  defp stage({:ok, _prologue}, %Conversation{player_turns: 0}), do: :prologue
  defp stage(_prologue, _conversation), do: :talk
end
