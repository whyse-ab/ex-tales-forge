defmodule TalesForgeWeb.CreationLive.Flow do
  @moduledoc """
  The call `TalesForgeWeb.CreationLive` makes for the player: asking the GM
  ("Begin the tale" is `TalesForgeWeb.CreationLive.BeginTale`).

  The starting assigns are in `TalesForgeWeb.CreationLive.Page`, and the
  player's lines in `TalesForgeWeb.CreationLive.Talk`. The draft row is
  created with the first line (`TalesForgeWeb.CreationLive.Keep`), and the
  page then moves to `/new/:adventure/:draft_id` with `push_patch`, so a
  reload resumes that draft.

  The GM runs in `start_async/3` under the name `:gm`; the LiveView hands the
  result to `TalesForgeWeb.CreationLive.Talk`.
  """
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [start_async: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.Conversation.LLMAdapter
  alias TalesForge.Characters.Creation.Turn

  @doc "Asks the GM about the draft's talk, in the background (`:asked` is its turn count)."
  @spec ask(Socket.t()) :: Socket.t()
  def ask(socket) do
    draft = socket.assigns.draft
    opts = [adapter: adapter(), draft_id: socket.assigns.draft_id]

    socket
    |> assign(:thinking, true)
    |> assign(:asked, length(draft.conversation.turns))
    |> assign(:asked_parts, draft.parts)
    |> start_async(:gm, fn -> Turn.answer(draft, opts) end)
  end

  defp adapter, do: Application.get_env(:ex_tales_forge, :creation_gm_adapter, LLMAdapter)
end
