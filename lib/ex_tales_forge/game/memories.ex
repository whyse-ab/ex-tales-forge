defmodule TalesForge.Game.Memories do
  @moduledoc """
  The memories of a game's player character (#1173, decision 0104), read from
  the chronicle (`TalesForge.Game.Chronicle.Memories`): for the Character tab
  and for the per-turn part of the GM prompt.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Memories

  @doc "The active memories of the player character of `game_id`: every starting memory, then the newest earned memories."
  @spec of_game(Ecto.UUID.t()) :: [map()]
  def of_game(game_id) do
    %{starting: starting, earned: earned} = active(game_id)
    starting ++ earned
  end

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

  @doc "The starting memories and the active earned memories (newest first) of the player character of `game_id`."
  @spec active(Ecto.UUID.t()) :: %{starting: [map()], earned: [map()]}
  def active(game_id),
    do: Memories.active(Chronicle.load(game_id), Chronicle.Cast.player(game_id))
end
