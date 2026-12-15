defmodule TalesForgeWeb.PlayLive.Moved do
  @moduledoc """
  The play panel after a chronicle command (#947). After a booked `move` the
  stored session has the new place, the people present and the clock, so
  the play panel reads them again.
  """

  alias TalesForge.Game

  @doc "The socket with the session and the cast read again after a booked `move`."
  @spec reload(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def reload(socket, %{facts: facts}) when is_list(facts) do
    if Enum.any?(facts, &match?(%{payload: %{"fact" => "move"}}, &1)) do
      id = socket.assigns.session.id

      socket
      |> Phoenix.Component.assign(:session, Game.get_session!(id))
      |> Phoenix.Component.assign(:cast, TalesForge.Characters.cast(id))
    else
      socket
    end
  end

  def reload(socket, _said), do: socket
end
