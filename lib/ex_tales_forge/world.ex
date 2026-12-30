defmodule TalesForge.World do
  @moduledoc """
  Owns: Places, locations and grids, positions, perception, prices, canon, fronts, scenes, adventures and the world clock.

  Does not belong here: Characters and Memory (use Characters). Turn rules, combat and trade (use Game). Prompt text (use Game). Items (use Items).

  The one public module of the World area (decision 0012). Other areas call
  this module, not the World internals. The public functions delegate at run
  time and are grouped by what callers need: places and moves, positions,
  what the character sees, prices, fronts and scenes. Perception stays in
  its own public module, `TalesForge.World.Perception`.

  No function gives the map grid to prompt code. Prompt code gets
  `surroundings/1`, which is what the character sees (decision 0010). Only
  the turn engine gets a grid, for the walk in the room.

  Types: the data that callers get back or pattern-match on.

    * `TalesForge.World.Locations.Position`: a character's grid position.
    * `TalesForge.World.Locations.Grid`: one grid of a place (World only).
    * `TalesForge.World.Locations.Seen`: what a character sees.
    * `TalesForge.World.Locations.Destination.t()`: where words send a character.
    * `t:fact/0`: one stored `world_fact` of a session (the canon review reads them).
  """

  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo

  alias TalesForge.World.{Fronts, Locations, Prices, Scenes}

  import Ecto.Query

  @fact_event "world_fact"

  @typedoc ~s(A fact: `%{"kind" => "fact" | "price" | "promise", "text" => ..., "source" => "pack" | "narration", ...}`.)
  @type fact :: %{optional(String.t()) => term()}

  @doc "The session's stored facts by entity id, oldest first."
  @spec stored_facts(String.t()) :: %{String.t() => [fact()]}
  def stored_facts(session_id) do
    from(e in SessionEvent,
      where: [game_session_id: ^session_id, kind: @fact_event],
      group_by: e.payload["entity_id"],
      select:
        {e.payload["entity_id"],
         fragment("array_agg(? ORDER BY ?, ?)", e.payload["fact"], e.inserted_at, e.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  # --- Public API for other areas (decision 0012) -----------------------------------
  #
  # Each function below delegates to a World internal at run time. No body of
  # an internal changes. Other areas call these functions, not the internals.

  # Places and moves

  @doc "Where the words `text` send the character (`TalesForge.World.Locations.Destination.of/3`)."
  @spec destination(map(), map(), String.t()) :: Locations.Destination.t()
  defdelegate destination(world, context, text), to: Locations.Destination, as: :of

  @doc "True when `text` names a place or a spot of the room (`TalesForge.World.Locations.Named.place_or_spot?/2`)."
  @spec place_or_spot?(map(), String.t()) :: boolean()
  defdelegate place_or_spot?(context, text), to: Locations.Named

  @doc "True when `words` name a spot of the room (`TalesForge.World.Locations.Named.spot?/2`)."
  @spec spot?(map(), String.t()) :: boolean()
  defdelegate spot?(context, words), to: Locations.Named

  # Positions

  @doc """
  The grids of the pack of `adventure_id`, by location id
  (`TalesForge.World.Locations.Pack.grids/1`). For the turn engine only;
  prompt code gets `surroundings/1`.
  """
  @spec grids(String.t()) :: %{String.t() => [Locations.Grid.t()]}
  defdelegate grids(adventure_id), to: Locations.Pack

  @doc "The grid of `place_id` at level `z` in `grids`, or nil (`TalesForge.World.Locations.Pack.grid/3`)."
  @spec place_grid(%{String.t() => [Locations.Grid.t()]}, String.t(), integer()) ::
          Locations.Grid.t() | nil
  defdelegate place_grid(grids, place_id, z), to: Locations.Pack, as: :grid

  @doc """
  The world with a grid position for one character. `placed` is the
  character id and its location id (`TalesForge.World.Locations.Positions.settle/3`).
  """
  @spec settle_position(
          map(),
          %{String.t() => [Locations.Grid.t()]},
          {String.t(), String.t() | nil}
        ) ::
          map()
  defdelegate settle_position(world, grids, placed), to: Locations.Positions, as: :settle

  @doc """
  The grid that character `id` stands in and its position there, or nil
  (`TalesForge.World.Locations.View.of/2`). For the walk in the room only;
  prompt code gets `surroundings/1`.
  """
  @spec grid_position(map(), String.t() | nil) ::
          {Locations.Grid.t(), Locations.Position.t()} | nil
  defdelegate grid_position(world, id), to: Locations.View, as: :of

  @doc """
  The world with character `id` moved from `from` to `to`
  (`TalesForge.World.Locations.Entrance.land/3`).
  """
  @spec land_position(
          map(),
          %{String.t() => [Locations.Grid.t()]},
          {String.t(), String.t() | nil, String.t() | nil}
        ) :: map()
  defdelegate land_position(world, grids, move), to: Locations.Entrance, as: :land

  @doc """
  Walks in compass direction `facing` on `grid` until blocked or on a child door
  (`TalesForge.World.Locations.GridWalk.walk_direction/3`).
  """
  @spec walk_direction(
          {Locations.Grid.t(), Locations.Position.t()},
          Locations.Position.facing(),
          MapSet.t(Locations.Grid.coord())
        ) :: {:ok, Locations.Position.t()} | {:blocked, String.t()}
  defdelegate walk_direction(view, facing, door_coords \\ MapSet.new()),
    to: Locations.GridWalk

  @doc """
  Where a walk from `position` toward `words` ends in `grid`: `{:moved, position}`
  or `{:no_move, words}` (`TalesForge.World.Locations.Walk.resolve/3`).
  """
  @spec walk_to(Locations.Grid.t(), Locations.Position.t(), String.t()) ::
          {:moved, Locations.Position.t()} | {:no_move, String.t()}
  defdelegate walk_to(grid, position, words), to: Locations.Walk, as: :resolve

  @doc """
  Where a walk from `{grid, position}` toward `words` ends, treating `doors` as
  child doors (`TalesForge.World.Locations.GridWalk.walk_to_doors/3`).
  """
  @spec walk_to_doors({Locations.Grid.t(), Locations.Position.t()}, String.t(), map()) ::
          {:moved, Locations.Position.t()} | {:no_move, String.t()}
  defdelegate walk_to_doors(view, words, doors), to: Locations.GridWalk

  @doc false
  @spec bar_cell?(term()) :: boolean()
  defdelegate bar_cell?(cell), to: Locations.Start, as: :bar?

  @doc "The cell at `coord` of `grid`, or nil (`TalesForge.World.Locations.Grid.at/2`)."
  @spec cell_at(Locations.Grid.t(), Locations.Grid.coord()) :: Locations.Cell.t() | nil
  defdelegate cell_at(grid, coord), to: Locations.Grid, as: :at

  @doc "The world with character `id` at `position`, or without a position (nil)."
  @spec put_position(map(), String.t(), Locations.Position.t() | nil) :: map()
  defdelegate put_position(world, id, position), to: Locations.Positions, as: :put

  # What the character sees

  @doc "The context with `\"spots\"` when the player character stands in a grid."
  @spec put_spots(map(), map()) :: map()
  defdelegate put_spots(context, world), to: Locations.Spots, as: :put

  @doc "What the player character sees, as prompt lines; nil when it has no position. Never the grid."
  @spec surroundings(map()) :: String.t() | nil
  defdelegate surroundings(world), to: Locations.Prompt

  @doc "One 'Around you' line for `/look` from `grid`, `position` and `doors`."
  @spec around_line(Locations.Grid.t(), Locations.Position.t(), %{
          Locations.Grid.coord() => String.t()
        }) :: String.t() | nil
  defdelegate around_line(grid, position, doors \\ %{}), to: Locations.Around

  @doc "The Map tab read model of the player character's grid, or nil (`TalesForge.World.Locations.MapView.of/2`)."
  @spec map_view(map(), %{String.t() => String.t()}) :: Locations.MapView.t() | nil
  defdelegate map_view(world, known), to: Locations.MapView, as: :of

  @doc "Deterministic grounded terrain event roll (`TalesForge.World.Locations.TerrainEvents.roll/1`)."
  @spec roll_terrain_event(Locations.TerrainEvents.input()) ::
          :quiet | {:event, Locations.TerrainEvents.kind()}
  defdelegate roll_terrain_event(input), to: Locations.TerrainEvents, as: :roll

  @doc "Grounded description of a terrain event kind (`TalesForge.World.Locations.TerrainEvents.describe/1`)."
  @spec terrain_event_text(Locations.TerrainEvents.kind() | String.t()) :: String.t() | nil
  defdelegate terrain_event_text(kind), to: Locations.TerrainEvents, as: :describe

  @doc "The time of day for `tick` (`TalesForge.World.Clock.period/1`)."
  @spec clock_period(non_neg_integer()) :: String.t()
  defdelegate clock_period(tick), to: TalesForge.World.Clock, as: :period

  # Prices

  @doc "Copper as the price line says it, for example \"3 silver\" (`TalesForge.World.Prices.money/1`)."
  @spec money(non_neg_integer()) :: String.t()
  defdelegate money(copper), to: Prices

  @doc false
  @spec price_for_trust(non_neg_integer(), number()) :: pos_integer()
  defdelegate price_for_trust(base_copper, trust), to: Prices, as: :for_trust

  # Fronts

  @doc "The session's fronts for the world simulation (`TalesForge.World.Fronts.sim_fronts/1`)."
  @spec sim_fronts(String.t()) :: [map()]
  defdelegate sim_fronts(session_id), to: Fronts

  @doc "Adds the fronts' tick to the turn's `multi` (`TalesForge.World.Fronts.persist_tick_multi/3`)."
  @spec persist_fronts(Ecto.Multi.t(), String.t(), map()) :: Ecto.Multi.t()
  defdelegate persist_fronts(multi, session_id, sim), to: Fronts, as: :persist_tick_multi

  # Scenes

  @doc "The session's opening scene, or nil (`TalesForge.World.Scenes.opening/1`)."
  @spec opening_scene(String.t()) :: TalesForge.World.Schemas.Scene.t() | nil
  defdelegate opening_scene(session_id), to: Scenes, as: :opening

  # Moves (#947)

  @doc "The place the words send the character out to, or nil (`TalesForge.World.Locations.Exits.way_out/3`)."
  @spec way_out(map(), String.t() | nil, String.t()) :: String.t() | nil
  defdelegate way_out(world, from, words), to: Locations.Exits

  @doc "The spot of `names` that `words` name (`TalesForge.World.Locations.Target.among/2`)."
  @spec spot_among(map(), String.t()) :: term()
  defdelegate spot_among(names, words), to: Locations.Target, as: :among

  @doc "The features of the world (`TalesForge.World.Features.of/1`)."
  @spec features(map()) :: [String.t()]
  defdelegate features(world), to: TalesForge.World.Features, as: :of

  @doc "The world with its clock advanced by `delta` ticks (`TalesForge.World.Clock.advance/2`)."
  @spec advance_clock(map(), integer()) :: map()
  defdelegate advance_clock(world, delta), to: TalesForge.World.Clock, as: :advance

  @doc "The pack `adventure_id` with `features` (`TalesForge.World.Pack.load/2`)."
  @spec pack(String.t(), [String.t()]) :: map()
  defdelegate pack(adventure_id, features), to: TalesForge.World.Pack, as: :load

  @doc "The world state of a new session of a pack (`TalesForge.World.Pack.materialize/2`)."
  @spec pack_world(String.t(), [String.t()]) :: map()
  defdelegate pack_world(adventure_id, features), to: TalesForge.World.Pack, as: :materialize

  @doc "The features of a new session (`TalesForge.World.Features.for_new_session/0`)."
  @spec new_session_features() :: [String.t()]
  defdelegate new_session_features, to: TalesForge.World.Features, as: :for_new_session

  @doc "One world-sim tick of the fronts and people (`TalesForge.World.Tick.tick/1`)."
  @spec tick(map()) :: {:ok, map()}
  defdelegate tick(input), to: TalesForge.World.Tick

  @doc "All worlds sorted by order (`TalesForge.World.Worlds.list/0`)."
  @spec worlds() :: [TalesForge.World.Worlds.t()]
  defdelegate worlds, to: TalesForge.World.Worlds, as: :list

  @doc "Fetches one world by id (`TalesForge.World.Worlds.fetch/1`)."
  @spec fetch_world(term()) :: {:ok, TalesForge.World.Worlds.t()} | :error
  defdelegate fetch_world(world_id), to: TalesForge.World.Worlds, as: :fetch

  @doc "Whether `term` is shaped like a world id (`TalesForge.World.Worlds.id?/1`)."
  @spec world_id?(term()) :: boolean()
  defdelegate world_id?(term), to: TalesForge.World.Worlds, as: :id?

  @doc "The offered adventures that belong to `world_id` (`TalesForge.World.Adventures.for_world/1`)."
  @spec world_adventures(term()) :: [TalesForge.World.Adventures.t()]
  defdelegate world_adventures(world_id), to: TalesForge.World.Adventures, as: :for_world

  @doc "The occupations and character aliases of the adventure `adventure_id` (`TalesForge.World.Adventures.Occupations.load/1`, #1205)."
  @spec occupations(String.t()) :: TalesForge.World.Adventures.Occupations.t()
  defdelegate occupations(adventure_id), to: TalesForge.World.Adventures.Occupations, as: :load

  @doc """
  The listed adventures, in home page order.

      iex> is_list(TalesForge.World.adventures())
      true
  """
  @spec adventures() :: [TalesForge.World.Adventures.t()]
  defdelegate adventures, to: TalesForge.World.Adventures, as: :list
end
