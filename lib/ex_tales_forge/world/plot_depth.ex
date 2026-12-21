defmodule TalesForge.World.PlotDepth do
  @moduledoc """
  Scores the plot plot depth of each place in an adventure. Read only.

  The input is the adventure map from `TalesForge.World.Pack.load/2`. The
  functions are pure: no LLM, no database, no processes.

  The route graph has two kinds of edges: the exits of a place, and the link
  between a place and its enclosing place. Each edge goes both ways.

  Each place gets four signals:

    * `hops`: the number of routes from the starting place (breadth first).
    * `agenda`: the present characters that have at least one concern.
    * `pull`: the hooks of present characters that name another place or
      character of the adventure.
    * `pushback`: the live fronts with a trigger on the place.

  The band rule (decision 0097) uses the limits in `@bands`:

    * `:shallow`: no agenda and no pushback.
    * `:deep`: an agenda of at least `:deep_agenda`, and at least
      `:deep_hooks` of pull plus pushback.
    * `:medium`: all other places.
  """

  @bands %{deep_agenda: 2, deep_hooks: 1}

  defmodule Place do
    @moduledoc "The plot depth signals of one place."
    @enforce_keys [:place, :name]
    defstruct place: nil,
              name: nil,
              hops: nil,
              unreachable?: false,
              dead_end?: false,
              routes: [],
              characters: [],
              agenda: 0,
              collision?: false,
              pull: 0,
              pushback: 0,
              band: :shallow

    @type t :: %__MODULE__{
            place: String.t(),
            name: String.t(),
            hops: non_neg_integer() | nil,
            unreachable?: boolean(),
            dead_end?: boolean(),
            routes: [String.t()],
            characters: [String.t()],
            agenda: non_neg_integer(),
            collision?: boolean(),
            pull: non_neg_integer(),
            pushback: non_neg_integer(),
            band: :deep | :medium | :shallow
          }
  end

  @type summary :: %{
          places: non_neg_integer(),
          unreachable: non_neg_integer(),
          dead_ends: non_neg_integer(),
          shallow: non_neg_integer()
        }

  @doc "The ids of the listed adventures (`TalesForge.World.Adventures.list/0`)."
  @spec adventure_ids() :: [String.t()]
  def adventure_ids, do: Enum.map(TalesForge.World.Adventures.list(), & &1.id)

  @doc "The band limits. Change them here."
  @spec bands() :: map()
  def bands, do: @bands

  @doc "The plot depth of each place in `adventure`, sorted by hops, then by place id."
  @spec places(map()) :: [Place.t()]
  def places(adventure) do
    world = boundary(adventure)
    routes = routes(world.places)
    hops = hops(routes, world.start)
    names = names(world)

    world.places
    |> Map.keys()
    |> Enum.map(&place(world, &1, %{routes: routes, hops: hops, names: names}))
    |> Enum.sort_by(&{&1.hops == nil, &1.hops, &1.place})
  end

  @doc "The whole-adventure counts over `places`."
  @spec summary([Place.t()]) :: summary()
  def summary(places) do
    %{
      places: length(places),
      unreachable: Enum.count(places, & &1.unreachable?),
      dead_ends: Enum.count(places, & &1.dead_end?),
      shallow: Enum.count(places, &(&1.band == :shallow))
    }
  end

  @doc "The band for the four signals of a place, with the limits in `@bands`."
  @spec band(Place.t()) :: :deep | :medium | :shallow
  def band(%Place{agenda: 0, pushback: 0}), do: :shallow

  def band(%Place{agenda: agenda, pull: pull, pushback: pushback}) do
    if agenda >= @bands.deep_agenda and pull + pushback >= @bands.deep_hooks,
      do: :deep,
      else: :medium
  end

  # The boundary: the legacy keys of World.Pack.load/2 become vocabulary names here.
  defp boundary(adventure) do
    %{
      start: adventure.starting_location_id,
      present_at_start: adventure[:initial_present_npc_ids] || [],
      places: adventure.locations,
      characters: adventure[:npcs] || [],
      fronts: adventure[:fronts] || []
    }
  end

  defp place(world, id, graph) do
    attrs = world.places[id]
    characters = present(world, id, attrs)
    agenda = Enum.count(characters, &agenda?/1)
    neighbours = Map.get(graph.routes, id, [])

    signals = %Place{
      place: id,
      name: attrs["name"] || id,
      hops: graph.hops[id],
      unreachable?: not Map.has_key?(graph.hops, id),
      dead_end?: length(neighbours) == 1,
      routes: neighbours,
      characters: Enum.map(characters, & &1["id"]),
      agenda: agenda,
      collision?: agenda >= 2,
      pull: Enum.sum_by(characters, &pull(&1, graph.names, id)),
      pushback: Enum.count(world.fronts, &pushback?(&1, id))
    }

    %{signals | band: band(signals)}
  end

  defp routes(places) do
    places
    |> Enum.flat_map(fn {id, attrs} -> edges(id, attrs, places) end)
    |> Enum.flat_map(fn {a, b} -> [{a, b}, {b, a}] end)
    |> Enum.uniq()
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {id, next} -> {id, Enum.sort(next)} end)
  end

  defp edges(id, attrs, places) do
    ((attrs["exits"] || []) ++ List.wrap(attrs["parent"]))
    |> Enum.filter(&Map.has_key?(places, &1))
    |> Enum.map(&{id, &1})
  end

  defp hops(routes, start), do: walk([start], %{start => 0}, routes)

  defp walk([], seen, _routes), do: seen

  defp walk([id | queue], seen, routes) do
    next = routes |> Map.get(id, []) |> Enum.reject(&Map.has_key?(seen, &1))
    seen = Enum.reduce(next, seen, &Map.put(&2, &1, seen[id] + 1))
    walk(queue ++ next, seen, routes)
  end

  defp present(world, id, attrs) do
    Enum.filter(world.characters, fn character ->
      character["default_location_id"] == id or attrs["keeper"] == character["id"] or
        (id == world.start and character["id"] in world.present_at_start)
    end)
  end

  defp agenda?(character), do: (character["concerns"] || []) != []

  # Names of places and characters, each with the id it points to.
  defp names(world) do
    places = Enum.map(world.places, fn {id, attrs} -> {attrs["name"] || id, id} end)
    characters = Enum.map(world.characters, &{&1["name"] || &1["id"], &1["id"]})
    Enum.reject(places ++ characters, fn {name, _id} -> name == "" end)
  end

  defp pull(character, names, place) do
    own = [character["id"], place]
    others = for {name, id} <- names, id not in own, do: String.downcase(name)
    Enum.count(character["hooks"] || [], &hook_names?(&1, others))
  end

  defp hook_names?(hook, others) do
    text = String.downcase(Enum.join([hook["text"] || "" | hook["names"] || []], " "))
    Enum.any?(others, &String.contains?(text, &1))
  end

  defp pushback?(%{"status" => "live"} = front, place),
    do: Enum.any?(front["triggers"] || [], &trigger_on?(&1, place))

  defp pushback?(_front, _place), do: false

  defp trigger_on?(trigger, place),
    do: trigger["location_id"] == place or place in (trigger["player_in"] || [])
end
