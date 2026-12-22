defmodule TalesForge.Game.Chronicle.Start do
  @moduledoc """
  Issue #922 (decision 0025): the starting facts of a session's chronicle,
  built from its characters, and the engine-charged spend.

  The starting facts hold, for each character: the person and its place,
  its purse in copper, its skills and stats (one `skills` fact, #980), its
  occupation and social traits (one `traits` fact, #1010), and its goods
  with their quantities. A player
  character's goods are its inventory (the shared basics and the class kit,
  `TalesForge.Characters.Creation.Kit`). An NPC's goods are its stock, with
  a `price` fact for each stock price and a `buys` fact when its definition
  lists what it buys (`Characters.Roster`, `Characters.Seeding`). Chronicle ids
  are the character ids (decision 0027).

  A `started` fact marks a chronicle that `TalesForge.Game.Instance` built this
  way. Only such a chronicle gets the facts of a character that joins later.

  Since #947 the starting facts also hold the places of the world: one
  `place` fact for each place, and one `features` fact (`Places.facts/1`).
  `/go` reads them back as a world map.

  Since #990 a seller's stock is booked in the seller's stock container, not
  with the seller (`Start.Containers`). Since #997 each place gets the
  containers that its world data in `priv/` authors (`Start.Rooms`). Since
  #1001 a seller carries its `"inventory"` apart from its stock, and an
  `"owns"` list books the containers a character owns (`Start.Goods`).
  Since #1022 the `thing` and `place` facts carry the appearance that
  `/look` reads, when the world data has one.
  Since #1023 a pack declares in `known_at_start` of `adventure.md` the NPCs
  whose names the player character knows at the start, by slug. The
  starting facts hold one `knows` fact for each. A pack with no
  `known_at_start` (as Swords of Tin Valley) starts with no known name
  (`Start.Known`).
  Since #1108 a pack declares in `starting_memories` of `adventure.md` what
  the player character remembers at the start, each with a `title` and a
  `text`. The starting facts hold one `memory` fact for each
  (`Start.Memories`).
  """

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Chronicle.Appearance
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Skills
  alias TalesForge.Game.Chronicle.Start.Containers
  alias TalesForge.Game.Chronicle.Start.Goods
  alias TalesForge.Game.Chronicle.Start.Hooks
  alias TalesForge.Game.Chronicle.Start.Known
  alias TalesForge.Game.Chronicle.Start.Memories
  alias TalesForge.Game.Chronicle.Start.Places
  alias TalesForge.Game.Chronicle.Start.Rooms
  alias TalesForge.Game.Chronicle.Traits
  alias TalesForge.Repo
  alias TalesForge.World.Coins

  @typedoc "A character row as the starting facts read it."
  @type character :: %{
          optional(:skills) => map() | nil,
          optional(:stats) => struct() | nil,
          id: String.t(),
          name: String.t() | nil,
          location_id: String.t() | nil,
          definition: map() | nil
        }

  @doc """
  The starting facts of `session_id` for the characters that `rows` does
  not know yet: all of them, with a `started` fact, when the chronicle is
  empty; the new ones when the chronicle has a `started` fact; none otherwise
  (a chronicle that tests seeded).
  """
  @spec facts(Ecto.UUID.t(), [Facts.row()]) :: [map()]
  def facts(session_id, rows) do
    started? = Facts.facts(rows, "started") != []

    cond do
      rows == [] ->
        (scene(Places.facts(session_id), characters(session_id)) ++
           Known.facts(session_id) ++
           Memories.facts(session_id))
        |> Memories.mark_players(session_id)

      started? ->
        known = Facts.people(rows)

        session_id
        |> characters()
        |> Enum.reject(&(&1.id in known))
        |> people(rows, rows)
        |> Memories.mark_players(session_id)

      true ->
        []
    end
  end

  @doc """
  The facts of a new chronicle: the `started` fact, the `places` facts
  (`Places.of/1`) and the facts of each of `characters`. The `appearances`
  lines of a place go on the `thing` facts of its fixtures and containers
  (`Rooms.facts/1`), not on the booked `place` fact (#1022).
  """
  @spec scene([map()], [character()]) :: [map()]
  def scene(places, characters) do
    room = Rooms.facts(places)
    booked = Enum.map(places, &Map.delete(&1, "appearances"))
    [%{"fact" => "started"} | booked] ++ room ++ people(characters, [], room)
  end

  # The facts of `characters`, with no hook that `rows` has already.
  defp people(characters, rows, booked) do
    characters |> Enum.flat_map(&facts_of(&1, booked)) |> Hooks.once(rows)
  end

  defp characters(session_id) do
    Repo.all(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id,
        order_by: [asc: c.slug],
        select: %{
          id: c.id,
          name: c.name,
          location_id: c.location_id,
          definition: c.definition,
          skills: c.skills,
          stats: c.stats
        }
    )
  end

  @doc "The starting facts of one character."
  @spec facts_of(character(), [map()]) :: [map()]
  def facts_of(character, booked \\ []) do
    id = character.id
    definition = character.definition || %{}
    {stock, holder} = Containers.stock(character, booked)
    goods = Goods.of(definition, id, holder)

    [
      # The role of an NPC (for example `innkeep`) is on its `thing` fact,
      # so the narrator names the person by the true role (#1028).
      %{"fact" => "thing", "id" => id, "name" => character.name || id, "kind" => "person"}
      |> Map.merge(Map.take(definition, ["role", "cue"]))
      |> Appearance.put(definition["appearance"]),
      %{"fact" => "at", "thing" => id, "place" => character.location_id},
      %{
        "fact" => "purse",
        "who" => id,
        "copper" => Coins.coin_total_copper(definition["coins"] || %{})
      },
      Skills.fact(character),
      Traits.fact(id, definition)
    ] ++
      stock ++
      Goods.facts(id, goods) ++
      Goods.owns(id, definition) ++
      trade_facts(character, goods)
  end

  # A character's trade rules and hooks from its definition: what it buys,
  # what it serves, and the hooks it knows (#899). The definition decides,
  # not who controls the character: a player definition has no `buys`, `serves` or `hooks`.
  defp trade_facts(character, goods) do
    definition = character.definition || %{}

    buys =
      case definition["buys"] do
        list when is_list(list) -> [%{"fact" => "buys", "buyer" => character.id, "items" => list}]
        _any -> []
      end

    served =
      for id <- definition["serves"] || [],
          Enum.any?(goods, &(&1.id == id)),
          do: %{"fact" => "served", "seller" => character.id, "item" => id}

    buys ++ served ++ Hooks.facts(character.id, definition["hooks"])
  end
end
