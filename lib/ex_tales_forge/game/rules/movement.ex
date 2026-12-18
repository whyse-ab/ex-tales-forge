defmodule TalesForge.Game.Rules.Movement.PlaceHit do
  @moduledoc false

  # One place named after a lead-in word (TalesForge.Game.Rules.Movement): the place
  # id, its hops from where the character is, the byte position in the
  # lower-cased text and the term that matched.
  defstruct id: nil, hops: 0, pos: 0, term: ""
end

defmodule TalesForge.Game.Rules.Movement do
  @moduledoc """
  Where the player character can go from here, and which place a player's
  words or an intent target mean. Pure functions over `world_state["locations"]`
  (the pack's locations, copied into the session).

  Movement is the server's job (AGENTS.md: the server applies state, the LLM
  narrates). Before this module the intent heuristic only recognised a move
  when the text named an adjacent exit by its full name ("market square"), so
  "I step into the square" or "head up to the cut" stayed at the inn while
  the GM narrated the walk, and the next turn snapped back to Brenna's bar
  (`docs/analysis-jev-baseline-2026-10-07.md`, §4).

  A location in the pack can carry three optional frontmatter keys:

  - `aliases`: other words for the place ("square", "the cut").
  - `door`: the exit "leave", "go outside" or "out the door" means, when the
    place has more than one exit (with one exit, that exit is the way out).
  - `checkpoint: true`: travel that passes through stops here (a watched
    approach), so "go to the orc nest" from the village ends at the cut.

  Travel reaches places up to three exits away in one turn.

  **Hierarchical locations** (board card 7aba0394, session feature
  `"hierarchical_locations"`, flag HIERARCHICAL_LOCATIONS). A place can name
  the place it is in with `parent` (an inn is in a village, a village is in a
  region). With the feature on:

  - each place links to its parent and to its children (`exits/2`), in
    addition to the hand-written exits, so travel goes up the tree and back
    down (inn, village, region, mine) within the same #{3} steps and stops
    at checkpoints;
  - "leave" and "go out" use the `door`, then the only exit, then the parent
    (`way_out/2`);
  - "go in" selects a child by name or alias, or the only child (`way_in/3`).

  With the feature off, movement uses only the hand-written exits.
  """

  alias TalesForge.Game.Rules.Movement.PlaceHit

  @max_hops 3

  # Words that put a place right after them in a sentence about going there.
  @lead_in ~r/\b(?:to|toward|towards|into|for|up|down|over|across|through|back|onto|reach|enter|visit)\s+(?:(?:the|that|this|a|old|its|their|his|her)\s+)*$/u
  @window 40

  @typedoc "A location map as stored in `world_state[\"locations\"]`."
  @type location :: %{optional(String.t()) => term()}

  @doc """
  The session's locations by id (`world_state["locations"]`), or an empty map.
  """
  @spec places(map() | nil) :: %{String.t() => location()}
  def places(%{"locations" => locations}) when is_map(locations), do: locations
  def places(_world), do: %{}

  @doc "True when the world (a world_state or a movement world) has hierarchical locations."
  @spec tree?(map() | nil) :: boolean()
  def tree?(world), do: TalesForge.World.Features.on?(world, "hierarchical_locations")

  @doc """
  The ids a character can go to from `id` in one step: the hand-written
  exits, and with hierarchical locations also the parent and the children.
  Only known places.

      iex> world = %{"features" => ["hierarchical_locations"], "locations" => %{
      ...>   "region" => %{}, "village" => %{"parent" => "region"},
      ...>   "inn" => %{"parent" => "village", "exits" => ["yard"]}, "yard" => %{"exits" => ["inn"]}}}
      iex> TalesForge.Game.Rules.Movement.exits(world, "inn")
      ["yard", "village"]
      iex> TalesForge.Game.Rules.Movement.exits(world, "village")
      ["region", "inn"]
      iex> TalesForge.Game.Rules.Movement.exits(Map.delete(world, "features"), "village")
      []
  """
  @spec exits(map(), String.t() | nil) :: [String.t()]
  def exits(world, id) when is_binary(id) do
    locations = places(world)
    hand = locations |> Map.get(id, %{}) |> Map.get("exits", []) |> List.wrap()
    tree = if tree?(world), do: List.wrap(parent(world, id)) ++ children(world, id), else: []

    (hand ++ tree)
    |> Enum.filter(&Map.has_key?(locations, &1))
    |> Enum.reject(&(&1 == id))
    |> Enum.uniq()
  end

  def exits(_world, _id), do: []

  @doc "The parent of `id` (its `parent` key), when that place exists."
  @spec parent(map(), String.t() | nil) :: String.t() | nil
  def parent(world, id) when is_binary(id) do
    locations = places(world)

    case get_in(locations, [id, "parent"]) do
      p when is_binary(p) -> if Map.has_key?(locations, p), do: p
      _ -> nil
    end
  end

  def parent(_world, _id), do: nil

  @doc "The children of `id` (the places whose `parent` is `id`), sorted by id."
  @spec children(map(), String.t() | nil) :: [String.t()]
  def children(world, id) when is_binary(id) do
    for {child, %{"parent" => ^id}} <- places(world), into: [], do: child
  end

  def children(_world, _id), do: []

  @doc """
  Location ids reachable from `from` within #{@max_hops} exits, nearest first,
  as `{id, hops}`. `from` itself is not included.

      iex> world = %{"locations" => %{
      ...>   "inn" => %{"exits" => ["square"]},
      ...>   "square" => %{"exits" => ["inn", "mine"]},
      ...>   "mine" => %{"exits" => ["square"]}}}
      iex> TalesForge.Game.Rules.Movement.reachable(world, "inn")
      [{"square", 1}, {"mine", 2}]
  """
  @spec reachable(map(), String.t() | nil) :: [{String.t(), pos_integer()}]
  def reachable(world, from) when is_binary(from) do
    bfs(world, {[{from, 0}], MapSet.new([from])}, [])
  end

  def reachable(_world, _from), do: []

  # The search frontier is `{queue, seen}`.
  defp bfs(_world, {[], _seen}, acc), do: Enum.reverse(acc)

  defp bfs(world, {[{id, hops} | queue], seen}, acc) when hops >= @max_hops do
    bfs(world, {queue, seen}, if(hops > 0, do: [{id, hops} | acc], else: acc))
  end

  defp bfs(world, {[{id, hops} | queue], seen}, acc) do
    next = world |> exits(id) |> Enum.reject(&MapSet.member?(seen, &1))

    acc = if hops > 0, do: [{id, hops} | acc], else: acc
    bfs(world, enqueue({queue, seen}, next, &{&1, hops + 1}), acc)
  end

  # Queues `next` (as `entry.(id)`) and marks it seen.
  defp enqueue({queue, seen}, next, entry),
    do: {queue ++ Enum.map(next, entry), Enum.reduce(next, seen, &MapSet.put(&2, &1))}

  @doc """
  Where travel from `from` toward `to` ends this turn: `to` itself, or the
  first `checkpoint` location on the shortest way there. `:error` when `to` is
  not reachable within #{@max_hops} exits (or is where the character already is).

      iex> world = %{"locations" => %{
      ...>   "square" => %{"exits" => ["cut"]},
      ...>   "cut" => %{"exits" => ["square", "nest"], "checkpoint" => true},
      ...>   "nest" => %{"exits" => ["cut"]}}}
      iex> TalesForge.Game.Rules.Movement.route(world, "square", "nest")
      {:ok, "cut"}
      iex> TalesForge.Game.Rules.Movement.route(world, "square", "cut")
      {:ok, "cut"}
      iex> TalesForge.Game.Rules.Movement.route(world, "square", "square")
      :error
  """
  @spec route(map(), String.t() | nil, String.t() | nil) :: {:ok, String.t()} | :error
  def route(world, from, to) when is_binary(from) and is_binary(to) and from != to do
    locations = places(world)

    case path(world, from, to) do
      nil -> :error
      steps -> {:ok, first_stop(locations, steps, to)}
    end
  end

  def route(_world, _from, _to), do: :error

  defp first_stop(locations, steps, to) do
    Enum.find(steps, to, fn id -> checkpoint?(Map.get(locations, id, %{})) end)
  end

  defp checkpoint?(%{"checkpoint" => true}), do: true
  defp checkpoint?(_location), do: false

  # Shortest path (excluding `from`) within @max_hops, or nil. `world`
  # (not only the locations) so that `exits/2` sees the features.
  defp path(world, from, to) do
    do_path(world, {[{from, []}], MapSet.new([from])}, to)
  end

  defp do_path(_world, {[], _seen}, _to), do: nil

  defp do_path(world, {[{id, trail} | queue], seen}, to) do
    if length(trail) >= @max_hops do
      do_path(world, {queue, seen}, to)
    else
      exits = world |> exits(id) |> Enum.reject(&MapSet.member?(seen, &1))

      case Enum.find(exits, &(&1 == to)) do
        nil ->
          do_path(world, enqueue({queue, seen}, exits, &{&1, trail ++ [&1]}), to)

        found ->
          trail ++ [found]
      end
    end
  end

  @doc """
  The exit "leave" or "go outside" means from `from`: the location's `door`,
  then (hierarchical locations) its parent, then its only exit. nil when the
  place has no door, no parent and not a single exit.

      iex> world = %{"locations" => %{"inn" => %{"exits" => ["square"]}, "square" => %{}}}
      iex> TalesForge.Game.Rules.Movement.way_out(world, "inn")
      "square"
      iex> tree = %{"features" => ["hierarchical_locations"], "locations" => %{
      ...>   "village" => %{}, "square" => %{},
      ...>   "inn" => %{"parent" => "village", "exits" => ["square"]}}}
      iex> TalesForge.Game.Rules.Movement.way_out(tree, "inn")
      "village"
  """
  @spec way_out(map(), String.t() | nil) :: String.t() | nil
  def way_out(world, from) when is_binary(from) do
    locations = places(world)

    case Map.get(locations, from, %{}) do
      %{"door" => door} when is_binary(door) and door != "" ->
        if Map.has_key?(locations, door), do: door

      place ->
        if(tree?(world), do: parent(world, from)) || only_route(place)
    end
  end

  def way_out(_world, _from), do: nil

  defp only_route(%{"exits" => [only]}), do: only
  defp only_route(_place), do: nil

  @doc """
  The child place "go in" means from `from` (hierarchical locations only):
  the child that `text` names by name or alias, else the only child. nil
  with the feature off, or with several children and none named.

      iex> world = %{"features" => ["hierarchical_locations"], "locations" => %{
      ...>   "village" => %{},
      ...>   "inn" => %{"name" => "Valley Inn", "parent" => "village", "aliases" => ["the tavern"]},
      ...>   "smithy" => %{"name" => "Smithy", "parent" => "village"}}}
      iex> TalesForge.Game.Rules.Movement.way_in(world, "village", "I go into the tavern")
      "inn"
      iex> TalesForge.Game.Rules.Movement.way_in(world, "village", "I go inside")
      nil
      iex> TalesForge.Game.Rules.Movement.way_in(world, "inn", "I go inside")
      nil
  """
  @spec way_in(map(), String.t() | nil, String.t()) :: String.t() | nil
  def way_in(world, from, text) when is_binary(from) and is_binary(text) do
    if tree?(world) do
      lowered = normalize(text)
      locations = places(world)
      kids = children(world, from)

      named =
        Enum.find(kids, fn id ->
          id
          |> match_terms(Map.get(locations, id, %{}))
          |> Enum.any?(&Regex.match?(~r/(?<![\w])#{Regex.escape(&1)}(?![\w])/u, lowered))
        end)

      named || only(kids)
    end
  end

  def way_in(_world, _from, _text), do: nil

  defp only([one]), do: one
  defp only(_list), do: nil

  @doc """
  Resolves an intent target (a location id, a place name or alias, in any
  case, with spaces or underscores) to a reachable location id.

      iex> world = %{"locations" => %{
      ...>   "inn" => %{"exits" => ["market_square"]},
      ...>   "market_square" => %{"name" => "Market Square", "aliases" => ["square"], "exits" => ["inn"]}}}
      iex> TalesForge.Game.Rules.Movement.resolve_place(world, "inn", "Market Square")
      {:ok, "market_square"}
      iex> TalesForge.Game.Rules.Movement.resolve_place(world, "inn", "the square")
      {:ok, "market_square"}
      iex> TalesForge.Game.Rules.Movement.resolve_place(world, "inn", "the moon")
      :error
  """
  @spec resolve_place(map(), String.t() | nil, String.t() | nil) :: {:ok, String.t()} | :error
  def resolve_place(world, from, target) when is_binary(target) do
    wanted = target |> normalize() |> strip_article()
    locations = places(world)

    world
    |> reachable(from)
    |> Enum.find_value(:error, fn {id, _hops} ->
      if wanted in terms(id, Map.get(locations, id, %{})), do: {:ok, id}
    end)
  end

  def resolve_place(_world, _from, _target), do: :error

  @doc """
  The reachable place a sentence sends the character to: a place name or alias
  that follows a word like "to", "toward", "into" or "up" ("head up to the
  cut", "step out into the square"). Several candidates: the one nearest the
  lead-in word wins, then the nearest place. nil when none does.

      iex> world = %{"locations" => %{
      ...>   "inn" => %{"exits" => ["market_square"]},
      ...>   "market_square" => %{"name" => "Market Square", "aliases" => ["the square"],
      ...>     "exits" => ["inn", "orc_nest"]},
      ...>   "orc_nest" => %{"name" => "Orc nest", "exits" => ["market_square"]}}}
      iex> TalesForge.Game.Rules.Movement.mentioned_place(world, "inn",
      ...>   "I head out toward the market square to claim the orc nest job")
      "market_square"
      iex> TalesForge.Game.Rules.Movement.mentioned_place(world, "inn", "Tell me about the orc nest")
      nil
  """
  @spec mentioned_place(map(), String.t() | nil, String.t()) :: String.t() | nil
  def mentioned_place(world, from, text) do
    case mentioned_places(world, from, text) do
      [{id, _pos} | _] -> id
      [] -> nil
    end
  end

  @doc """
  Every reachable place named after a lead-in word in `text`, as `{id,
  position}` (byte offset in the lower-cased text), earliest first, then
  nearest. The intent step uses the position to check that a verb of motion
  comes just before.
  """
  @spec mentioned_places(map(), String.t() | nil, String.t()) :: [{String.t(), non_neg_integer()}]
  def mentioned_places(world, from, text) when is_binary(text) do
    lowered = normalize(text)
    locations = places(world)

    world
    |> reachable(from)
    |> Enum.flat_map(fn {id, hops} -> hits(lowered, Map.get(locations, id, %{}), {id, hops}) end)
    |> Enum.sort_by(&rank/1)
    |> Enum.map(&{&1.id, &1.pos})
  end

  def mentioned_places(_world, _from, _text), do: []

  defp hits(lowered, location, {id, hops}) do
    for term <- match_terms(id, location),
        pos <- led_in_matches(lowered, term),
        do: %PlaceHit{id: id, hops: hops, pos: pos, term: term}
  end

  # Earliest first, then nearest, then the longer term.
  defp rank(%PlaceHit{pos: pos, hops: hops, term: term}), do: {pos, hops, -byte_size(term)}

  # Words to look for in running text: the id as words and the name without a
  # leading "the", and the aliases as written ("the cut" must say "the cut",
  # so "to cut off the chill" is no place).
  defp match_terms(id, location) do
    named =
      Enum.map(
        present([String.replace(id, "_", " "), location["name"]]),
        &strip_article(normalize(&1))
      )

    Enum.uniq(named ++ Enum.map(present(List.wrap(location["aliases"])), &normalize/1))
  end

  defp present(words), do: Enum.filter(words, &(is_binary(&1) and &1 != ""))

  # Positions of `term` (whole words) in `text` that a lead-in word precedes.
  defp led_in_matches(text, term) do
    ~r/(?<![\w])#{Regex.escape(term)}(?![\w])/u
    |> Regex.scan(text, return: :index)
    |> Enum.flat_map(fn [{pos, _len}] ->
      start = max(pos - @window, 0)
      before = binary_part(text, start, pos - start)
      if Regex.match?(@lead_in, before), do: [pos], else: []
    end)
  end

  @doc """
  The words that name a location: its id (with underscores and as words), its
  name, its aliases, each lower-cased and without a leading "the".

      iex> TalesForge.Game.Rules.Movement.terms("orc_approach", %{"name" => "Cut above the nest", "aliases" => ["the cut"]})
      ["orc_approach", "orc approach", "cut above the nest", "cut"]
  """
  @spec terms(String.t(), location()) :: [String.t()]
  def terms(id, location) do
    [id, String.replace(id, "_", " "), Map.get(location, "name") | List.wrap(location["aliases"])]
    |> present()
    |> Enum.map(&(&1 |> normalize() |> strip_article()))
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
  end

  @doc """
  Display name of a location id (its `name`, else the id).

      iex> TalesForge.Game.Rules.Movement.name(%{"locations" => %{"inn" => %{"name" => "Valley Inn"}}}, "inn")
      "Valley Inn"
  """
  @spec name(map(), String.t() | nil) :: String.t() | nil
  def name(_world, nil), do: nil

  def name(world, id) do
    world |> places() |> Map.get(id, %{}) |> Map.get("name", id)
  end

  defp normalize(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[’']/u, "'")
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
  end

  defp strip_article("the " <> rest), do: rest
  defp strip_article(text), do: text
end

defmodule TalesForge.Game.Rules.Travel do
  @moduledoc """
  Game time for a move from the place tree (board card 7aba0394, PR 2; flag
  HIERARCHICAL_LOCATIONS, session feature `"hierarchical_locations"`).

  A place can carry three optional keys in its frontmatter:

  - `at: [x, y]`: its position in its parent, in cells of the parent;
  - `cell_m`: the size of one of its own cells in metres;
  - `scale`: `building`, `settlement` or `region`. It gives the default
    `cell_m` (#{inspect(%{"building" => 2, "settlement" => 20, "region" => 200})}).

  The distance between two places is measured in their lowest common
  ancestor: each place is replaced by its ancestor that is a child of that
  ancestor, and the distance is the straight line between those `at`
  positions times the ancestor's `cell_m`. A move into or out of a place
  (child and parent) has distance 0. The walk speed is #{80} m a minute.

  The game time is the walk time rounded to the nearest 15-minute tick
  (`TalesForge.World.Clock`). Thus a step inside a building or a village
  costs no tick, and travel at region scale costs ticks by distance.

  Pure: no Repo, no LLM.
  """

  alias TalesForge.Game.Rules.Movement
  alias TalesForge.World.Clock

  @cell_m %{"building" => 2, "settlement" => 20, "region" => 200}
  @walk_m_per_minute 80

  @doc """
  The walk time in minutes from `from` to `to`, or nil when a place on the
  way has no position (the caller keeps the old cost).

      iex> world = %{"locations" => %{
      ...>   "region" => %{"scale" => "region"},
      ...>   "village" => %{"parent" => "region", "at" => [0, 0], "scale" => "settlement"},
      ...>   "mine" => %{"parent" => "region", "at" => [6, 8]},
      ...>   "inn" => %{"parent" => "village", "at" => [1, 1]},
      ...>   "square" => %{"parent" => "village", "at" => [2, 1]}}}
      iex> TalesForge.Game.Rules.Travel.minutes(world, "inn", "square")
      0
      iex> TalesForge.Game.Rules.Travel.minutes(world, "inn", "mine")
      25
      iex> TalesForge.Game.Rules.Travel.minutes(world, "inn", "village")
      0
  """
  @spec minutes(map(), String.t() | nil, String.t() | nil) :: non_neg_integer() | nil
  def minutes(world, from, to) when is_binary(from) and is_binary(to) do
    case meters(world, from, to) do
      nil -> nil
      m -> round(m / @walk_m_per_minute)
    end
  end

  def minutes(_world, _from, _to), do: nil

  @doc """
  The ticks a move costs: the walk time rounded to the nearest tick, or nil
  when the feature is off or a position is missing.

      iex> world = %{"features" => ["hierarchical_locations"], "locations" => %{
      ...>   "region" => %{"cell_m" => 500},
      ...>   "village" => %{"parent" => "region", "at" => [0, 0]},
      ...>   "mine" => %{"parent" => "region", "at" => [3, 4]}}}
      iex> TalesForge.Game.Rules.Travel.ticks(world, "village", "mine")
      2
      iex> TalesForge.Game.Rules.Travel.ticks(Map.delete(world, "features"), "village", "mine")
      nil
  """
  @spec ticks(map(), String.t() | nil, String.t() | nil) :: non_neg_integer() | nil
  def ticks(world, from, to) do
    with true <- Movement.tree?(world),
         minutes when is_integer(minutes) <- minutes(world, from, to) do
      round(minutes / Clock.minutes_per_tick())
    else
      _ -> nil
    end
  end

  @doc "The distance in metres between `from` and `to`, or nil (see the moduledoc)."
  @spec meters(map(), String.t(), String.t()) :: float() | nil
  def meters(world, from, to) do
    a = chain(world, from)
    b = chain(world, to)

    case Enum.find(a, &(&1 in b)) do
      nil ->
        nil

      common ->
        with {:ok, pa} <- position_in(world, a, common),
             {:ok, pb} <- position_in(world, b, common),
             cell when is_number(cell) <- cell_m(world, common) do
          distance(pa, pb) * cell
        else
          _ -> nil
        end
    end
  end

  # The place and its ancestors, nearest first.
  defp chain(world, id) do
    Stream.unfold(id, fn
      nil -> nil
      current -> {current, Movement.parent(world, current)}
    end)
    |> Enum.take(6)
  end

  # The position, in `common`, of the ancestor of the chain that is a child
  # of `common`. The common place itself stands at its entry, [0, 0].
  defp position_in(world, chain, common) do
    case Enum.take_while(chain, &(&1 != common)) do
      [] -> {:ok, {0, 0}}
      below -> at(world, List.last(below))
    end
  end

  defp at(world, id) do
    case get_in(Movement.places(world), [id, "at"]) do
      [x, y] when is_number(x) and is_number(y) -> {:ok, {x, y}}
      _ -> :error
    end
  end

  defp distance({x1, y1}, {x2, y2}), do: :math.sqrt((x1 - x2) ** 2 + (y1 - y2) ** 2)

  @doc """
  The size of one cell of `id` in metres: its `cell_m`, else the default of
  its `scale`, else nil.

      iex> TalesForge.Game.Rules.Travel.cell_m(%{"locations" => %{"inn" => %{"scale" => "building"}}}, "inn")
      2
  """
  @spec cell_m(map(), String.t()) :: number() | nil
  def cell_m(world, id) do
    place = Map.get(Movement.places(world), id, %{})

    case place["cell_m"] do
      m when is_number(m) and m > 0 -> m
      _ -> Map.get(@cell_m, place["scale"])
    end
  end
end

defmodule TalesForge.Game.Rules.Arrivals do
  @moduledoc """
  People the world tick moved to the player's place (a front's
  `move_people` with `"@player"`, e.g. the Tinjacks coming for their share):
  one `npc.arrived` session event each, and `"arrived_npcs"` in the world so
  that the GM prompt of the next turn says who walked in (playtest session
  39fcbc9d, 2026-10-21: Rusk and Cobb appeared at the player's side and the
  GM was told nothing).

      iex> before = [%{npc_id: "rusk", runtime_state: %{"location_id" => "valley_inn"}}]
      iex> after_tick = [%{npc_id: "rusk", runtime_state: %{"location_id" => "smithy"}}]
      iex> TalesForge.Game.Rules.Arrivals.of(before, after_tick, "smithy")
      ["rusk"]
      iex> TalesForge.Game.Rules.Arrivals.of(after_tick, after_tick, "smithy")
      []
  """

  @doc "The ids of the people at `here` after the tick who were elsewhere before it."
  @spec of([map()], [map()], String.t() | nil) :: [String.t()]
  def of(people_before, people_after, here) do
    was = Map.new(people_before, &{&1.npc_id, place(&1)})

    for person <- people_after,
        place(person) == here and was[person.npc_id] != here,
        do: person.npc_id
  end

  @doc """
  The turn's events and the sim after the tick, with one `npc.arrived` event
  per person who came to the player's place (`world`) and the ids in the sim
  (`:arrived`).
  """
  @spec after_tick({[map()], map()}, [map()], map()) :: {[map()], map()}
  def after_tick({events, sim}, people_before, %{"location_id" => here} = world) do
    arrived = of(people_before, sim.people, here)
    {events ++ events(arrived, here, world["world_tick"]), Map.put(sim, :arrived, arrived)}
  end

  defp events(arrived, here, tick) do
    for id <- arrived do
      %{
        "kind" => "npc.arrived",
        "actor" => id,
        "player_aware" => true,
        "tick" => tick,
        "location_id" => here,
        "payload" => %{"npc_id" => id, "location_id" => here}
      }
    end
  end

  @doc "The world with the sim's arrivals of this tick (none: the key goes)."
  @spec put(map(), map()) :: map()
  def put(world, %{arrived: [_ | _] = arrived}), do: Map.put(world, "arrived_npcs", arrived)
  def put(world, _sim), do: Map.delete(world, "arrived_npcs")

  @doc """
  People a front moved this tick (e.g. the Tinjacks walking into the inn) are
  present this turn, not only from the next one.
  """
  @spec present(map(), [map()]) :: map()
  def present(world, []), do: world

  def present(world, people) do
    present = for person <- people, place(person) == world["location_id"], do: person.npc_id

    Map.put(world, "present_npcs", Enum.sort(present))
  end

  @doc """
  The GM line for the people who walked in on the last tick (the
  `"arrived_npcs"` of the world before this turn) still present, or nil
  (playtest v392: Rusk "strode into" the inn the player went back to).
  `people` are the present people, each as the GM names them (#1023).

      iex> TalesForge.Game.Rules.Arrivals.line(["rusk"], %{"rusk" => "Rusk (rusk)"})
      "Just arrived: Rusk (rusk) walked in here since the last turn. Narrate them as newly here."
      iex> TalesForge.Game.Rules.Arrivals.line(["rusk"], %{"innkeep" => "Brenna Holt (innkeep)"})
      nil
      iex> TalesForge.Game.Rules.Arrivals.line(nil, %{})
      nil
  """
  @spec line([String.t()] | nil, %{String.t() => String.t()}) :: String.t() | nil
  def line(ids, people) do
    case Enum.filter(ids || [], &Map.has_key?(people, &1)) do
      [] ->
        nil

      here ->
        "Just arrived: #{Enum.map_join(here, " and ", &people[&1])} walked in here since the last turn. Narrate them as newly here."
    end
  end

  defp place(person), do: person.runtime_state["location_id"]
end
