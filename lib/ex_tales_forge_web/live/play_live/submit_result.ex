defmodule TalesForgeWeb.PlayLive.SubmitResult do
  @moduledoc """
  The result of a stored submit (#1053), shown on the play page when it comes
  back over PubSub, and the failure line of a submit whose task died.
  """

  import Phoenix.Component, only: [assign: 3, update: 3]

  import Phoenix.LiveView,
    only: [stream: 4]

  alias TalesForge.Game
  alias TalesForge.Repo
  alias TalesForgeWeb.PlayLive.BookmarkEvents
  alias TalesForgeWeb.PlayLive.Moved
  alias TalesForgeWeb.PlayLive.Submit

  @doc "Shows the result of a stored submit (#1053) and unlocks the input."
  @spec resolved(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  # A chronicle reply is stored in the story too, so the stream is read again
  # and shows it once.
  def resolved(socket, {:chronicle, _text, said}) do
    socket
    |> done()
    |> reload_entries()
    |> Moved.reload(said)
    |> update(:session, &Game.put_goods/1)
  end

  # The submit lost a race with another turn of the session (#676).
  def resolved(socket, :busy), do: busy(socket)

  def resolved(socket, {:failed, reason}) do
    socket |> Submit.submit_failed(reason) |> reload_entries()
  end

  defp busy(socket) do
    socket |> Submit.drop_pending_action() |> reload_entries()
  end

  @doc "After the submit task died: shows the failure line when the work stopped."
  @spec interrupted(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def interrupted(socket) do
    case Game.pending_submit(socket.assigns.session.id) do
      {:interrupted, _text} -> socket |> done() |> reload_entries()
      _running_or_none -> socket
    end
  end

  defp done(socket), do: assign(socket, :thinking, false)

  defp reload_entries(socket) do
    session = Repo.preload(socket.assigns.session, [:turns, :scenes], force: true)
    marked = BookmarkEvents.init(session.id).marked
    entries = session |> Game.transcript() |> BookmarkEvents.mark_entries(marked)

    socket
    |> assign(:session, session)
    |> Submit.drop_pending_action()
    |> stream(:entries, entries, reset: true)
  end
end
