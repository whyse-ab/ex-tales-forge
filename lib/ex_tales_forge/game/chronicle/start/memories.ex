defmodule TalesForge.Game.Chronicle.Start.Memories do
  @moduledoc """
  What the player character remembers at the start of a game (#1108): one
  `player` fact for each player character, and one `memory` fact for each
  player character and each entry in
  `starting_memories` of the adventure's `adventure.md`. An adventure with no
  `starting_memories` gives no fact.
  """

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo

  @doc "The `memory` facts of the game `game_id` at the start, from `starting_memories` of its world state."
  @spec facts(Ecto.UUID.t()) :: [map()]
  def facts(game_id) do
    world =
      Repo.one(from g in GameSession, where: g.id == ^game_id, select: g.world_state) || %{}

    players = players(game_id)
    # The player fact marks whose earned memories the engine books (#1173).
    for(who <- players, do: %{"fact" => "player", "who" => who}) ++
      of(players, List.wrap(world["starting_memories"]))
  end

  @doc "One `memory` fact for each of `players` and each of `memories`."
  @spec of([String.t()], [map()]) :: [map()]
  def of(players, memories) do
    for who <- players,
        %{"title" => title, "text" => text} <- memories,
        do: %{"fact" => "memory", "who" => who, "title" => title, "text" => text}
  end

  @doc "The memories as GM prompt lines, or an empty string with no memory."
  @spec prompt([map()] | nil) :: String.t()
  def prompt(memories) do
    case List.wrap(memories) do
      [] ->
        ""

      memories ->
        lines = Enum.map_join(memories, "\n", &"- #{&1["title"]}: #{&1["text"]}")

        "\n## Starting memories — the character remembers this\n" <>
          "The player knows these memories. Keep to them and build on them.\n" <> lines
    end
  end

  defp players(game_id) do
    Repo.all(
      from c in GameCharacter,
        where: c.game_session_id == ^game_id and c.controller in ~w(player bot),
        order_by: [asc: c.slug],
        select: c.id
    )
  end
end
