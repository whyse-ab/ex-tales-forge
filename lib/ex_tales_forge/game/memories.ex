defmodule TalesForge.Game.Memories do
  @moduledoc """
  The memories of a game's player character (#1173, decision 0104), read from
  the chronicle (`TalesForge.Game.Chronicle.Memories`): for the Character tab
  and for the per-turn part of the GM prompt.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Memories

  @doc "The active memories of the player character of `session_id`: every starting memory, then the newest earned memories."
  @spec of_session(Ecto.UUID.t()) :: [map()]
  def of_session(session_id) do
    %{starting: starting, earned: earned} = active(session_id)
    starting ++ earned
  end

  @doc "The active earned memories of the player character of `session_id`, newest first."
  @spec earned(Ecto.UUID.t()) :: [map()]
  def earned(session_id), do: active(session_id).earned

  @doc "The earned memories of a GM context as a per-turn prompt section, or nil with none."
  @spec section(map()) :: String.t() | nil
  def section(%{memories: [_ | _] = memories}) do
    lines = Enum.map_join(memories, "
", &"- #{&1["title"]}: #{&1["text"]}")

    "## Earned memories — newest first
" <>
      "The character remembers these things from play. Keep to them and build on them.
" <> lines
  end

  def section(_context), do: nil

  defp active(session_id),
    do: Memories.active(Chronicle.load(session_id), Chronicle.Cast.player(session_id))
end
