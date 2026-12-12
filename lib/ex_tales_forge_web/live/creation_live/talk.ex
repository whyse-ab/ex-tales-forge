defmodule TalesForgeWeb.CreationLive.Talk do
  @moduledoc """
  The player's side of the talk on the creation page
  (`TalesForgeWeb.CreationLive`): the line box, each line, the GM's answer,
  and "Begin the tale".

  A line is saved with the draft before the GM is asked
  (`TalesForgeWeb.CreationLive.Flow.ask/1`), so a reload or a failed answer
  keeps it. A line or Begin while the GM is thinking waits for the answer,
  and a lost answer is asked again on mount (`TalesForgeWeb.CreationLive.Queue`).
  """
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [connected?: 1]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.{Conversation, Draft, Turn}
  alias TalesForgeWeb.CreationLive.{FillOnBegin, Flow, Keep, Queue, Struck, Unsaved}

  @doc "The events of the line box and Begin: `line`, `say` and `begin`."
  @spec handle(String.t(), map(), Socket.t()) :: Socket.t()
  def handle("line", %{"line" => text}, socket),
    do: assign(socket, :line, String.slice(text, 0, 500))

  def handle("say", %{"line" => text}, socket), do: say(socket, text)
  def handle(event, _params, socket) when event != "begin", do: socket

  def handle("begin", _params, %{assigns: %{thinking: false}} = socket),
    do: FillOnBegin.run(socket)

  def handle("begin", _params, socket) do
    Queue.log(socket, "begin_waits")
    assign(socket, :begin_after, true)
  end

  defp say(socket, text) do
    Queue.said(socket, text)
    socket = assign(socket, :line, "")

    case Turn.said(current(socket), text) do
      {:ok, draft} ->
        if socket.assigns.thinking, do: Queue.log(socket, "waiting")
        asked(Keep.try_store(socket, draft, Unsaved.line(text)))

      {:error, reason} ->
        socket |> assign(:line, text) |> Queue.dropped(reason, text)
    end
  end

  # The GM is asked about a line that was saved; one that was not is back in the box.
  defp asked({:unsaved, socket}), do: socket
  defp asked({_saved, %{assigns: %{thinking: true}} = socket}), do: socket
  defp asked({_saved, socket}), do: Flow.ask(socket)

  @doc "On a connected mount: asks the GM again, once, for an answer lost in a reconnect."
  @spec resume(Socket.t()) :: Socket.t()
  def resume(socket) do
    draft = socket.assigns.draft

    if connected?(socket) and socket.assigns.draft_id != nil and Queue.lost_answer?(draft) do
      Queue.log(socket, "asked_again")
      Flow.ask(Keep.store(socket, %{draft | reasked: draft.conversation.player_turns}))
    else
      socket
    end
  end

  @doc """
  The GM's answer arrived: the draft after the turn, with the lines said
  meanwhile after it (then the GM is asked again), or a waiting Begin. The
  struck-through values go (`TalesForgeWeb.CreationLive.Struck`).
  """
  @spec answered(Socket.t(), Draft.t()) :: Socket.t()
  def answered(socket, draft) do
    {draft, waiting} =
      Queue.merge(draft, current(socket), %{
        from: socket.assigns.asked,
        asked_parts: socket.assigns[:asked_parts] || %{}
      })

    socket = socket |> assign(:thinking, false) |> Struck.clear() |> Keep.store(draft)

    cond do
      waiting > 0 -> Flow.ask(socket)
      socket.assigns.begin_after -> FillOnBegin.run(socket)
      true -> socket
    end
  end

  @doc "The GM's task crashed: the fixed apology, and the player's lines stay."
  @spec failed(Socket.t()) :: Socket.t()
  def failed(socket) do
    talk = Conversation.apologise(Queue.asked(socket.assigns.conversation, socket.assigns.asked))
    answered(socket, %{socket.assigns.draft | conversation: talk})
  end

  defp current(socket), do: %{socket.assigns.draft | conversation: socket.assigns.conversation}
end
