defmodule TalesForgeWeb.CreationLive.Flow do
  @moduledoc """
  The two calls `TalesForgeWeb.CreationLive` makes for the player: asking the
  GM and "Begin the tale".

  The starting assigns are in `TalesForgeWeb.CreationLive.Page`, and the
  player's lines in `TalesForgeWeb.CreationLive.Talk`. The draft row is
  created with the first line (`TalesForgeWeb.CreationLive.Keep`), and the
  page then moves to `/new/:adventure/:draft_id` with `push_patch`, so a
  reload resumes that draft.

  The GM runs in `start_async/3` under the name `:gm`; the LiveView hands the
  result to `TalesForgeWeb.CreationLive.Talk`.
  """
  use TalesForgeWeb, :verified_routes

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_navigate: 2, put_flash: 3, start_async: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation.{Begin, Turn}
  alias TalesForge.CharacterCreation.Conversation.LLMAdapter

  @doc "Asks the GM about the draft's talk, in the background (`:asked` is its turn count)."
  @spec ask(Socket.t()) :: Socket.t()
  def ask(socket) do
    draft = socket.assigns.draft
    opts = [adapter: adapter(), draft_id: socket.assigns.draft_id]

    socket
    |> assign(:thinking, true)
    |> assign(:asked, length(draft.conversation.turns))
    |> start_async(:gm, fn -> Turn.answer(draft, opts) end)
  end

  @doc "Begin the tale: the session and the game page, or a flash."
  @spec begin(Socket.t()) :: Socket.t()
  def begin(socket) do
    %{owner: owner, draft_id: draft_id, draft: draft, adventure_name: title} = socket.assigns

    case Begin.run({owner, draft_id}, draft, title) do
      {:ok, session} ->
        socket |> assign(:beginning, true) |> push_navigate(to: ~p"/play/#{session.id}")

      {:error, _reason} ->
        socket
        |> assign(:begin_after, false)
        |> put_flash(:error, "Could not begin the tale. Please try again.")
    end
  end

  defp adapter, do: Application.get_env(:ex_tales_forge, :creation_gm_adapter, LLMAdapter)
end
