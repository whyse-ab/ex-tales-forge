defmodule TalesForgeWeb.PlayLive.Moved do
  @moduledoc """
  The play panel after a chronicle command (#947). A command can move the
  player character: a booked `move` changes the place, the characters present
  and the clock, and a walk on the grid changes only the stored position
  (#1066). So the play panel reads the session again after each command, and
  the characters again after a booked `move`.
  """

  alias TalesForge.Game
  alias TalesForgeWeb.PlayLive.SceneImage

  @doc "The socket with the session read again, and the characters too after a booked `move`."
  @spec reload(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def reload(socket, %{facts: facts}) when is_list(facts) do
    id = socket.assigns.session.id
    session = Game.get_session!(id)

    socket =
      Phoenix.Component.assign(socket,
        session: session,
        scene_image_url: SceneImage.current(session)
      )

    if Enum.any?(facts, &people_fact?/1) do
      TalesForgeWeb.PlayLive.People.assign(socket, id)
    else
      socket
    end
  end

  def reload(socket, _said), do: socket

  # A move changes who is near. A memory or knows fact changes What you remember.
  defp people_fact?(%{payload: %{"fact" => fact}}), do: fact in ~w(move memory knows)
  defp people_fact?(_row), do: false
end
