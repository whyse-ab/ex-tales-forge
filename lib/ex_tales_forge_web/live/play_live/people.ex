defmodule TalesForgeWeb.PlayLive.People do
  @moduledoc """
  The people of the play page: the session's cast and the people that the
  player character does not know by name (`TalesForge.Game.strangers/1`,
  #1023). A stranger shows the appearance in the Present panel and as the
  heading of their lines, not the name.
  """

  alias TalesForge.Game

  @doc "The socket with `:cast`, `:strangers` and `:memories` of the session `session_id` read again."
  @spec assign(Phoenix.LiveView.Socket.t(), Ecto.UUID.t()) :: Phoenix.LiveView.Socket.t()
  def assign(socket, session_id) do
    Phoenix.Component.assign(socket,
      cast: TalesForge.Characters.cast(session_id),
      strangers: Game.strangers(session_id),
      memories: Game.memories(session_id)
    )
  end

  @doc "The heading of a line of the NPC of `payload`: the appearance of a stranger, else the name."
  @spec heading(map(), map()) :: String.t()
  def heading(strangers, %{npc_id: id, npc_name: name}),
    do: get_in(strangers, [id, "appearance"]) || name
end
