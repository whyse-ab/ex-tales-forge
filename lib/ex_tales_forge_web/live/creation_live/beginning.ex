defmodule TalesForgeWeb.CreationLive.Beginning do
  @moduledoc """
  While the tale is beginning (`TalesForgeWeb.CreationLive.Flow.begin/1`
  is moving the player to the game), every event on the creation page is
  ignored. Each one is logged at warning, with the length of a line only,
  never its words, so a lost line shows in the logs.
  """
  require Logger

  alias Phoenix.LiveView.Socket

  @doc "Logs the ignored `event` and returns the socket as it is."
  @spec ignore(Socket.t(), String.t(), map()) :: Socket.t()
  def ignore(socket, event, params) do
    len = String.length(to_string(params["line"] || params["text"] || ""))

    Logger.warning(
      "creation event dropped reason=beginning event=#{event} draft=#{socket.assigns.draft_id || "new"} len=#{len}"
    )

    socket
  end
end
