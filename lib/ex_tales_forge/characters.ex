defmodule TalesForge.Characters do
  @moduledoc """
  Owns: Characters, one shape for players and NPCs: creation, drafts, roster and Memory.

  Does not belong here: Places and perception (use World). Turn rules and sessions (use Game). Items (use Items). Player accounts (use Accounts).

  The one public module of the Characters area (decision 0012). Other areas
  call this module, not the modules under `TalesForge.Characters.*`. Memory
  is part of a character (decision 0011), so this module is also the door to
  `TalesForge.Characters.Memory`.

  Each function delegates to the internal modules at run time. This module
  adds no compile-time dependency.

  ## Types

  These modules are data, not logic. Other areas can name them and match
  on them:

    * `TalesForge.Characters.GameCharacter`: the character struct and its pure
      functions `from_sheet/1`, `put/3`, `sheet_value/2`, `to_sheet/1`,
      `from_schema/1` and the type `t/0`.
    * `TalesForge.Characters.Schemas.GameCharacter`: the `characters` row.
    * `TalesForge.Characters.Memory.Entry`: one memory row.
    * `TalesForge.Characters.Drafts.StoredDraft`: a stored creation draft.
    * `TalesForge.Characters.Creation.Draft`: a creation draft.

  The creation page calls `TalesForge.Characters.Creation` and
  `TalesForge.Characters.Drafts` directly. That door is a follow-up.
  """

  alias TalesForge.Characters.{
    Bookmarks,
    Defaults,
    GameCharacter,
    Initiative,
    Intentions,
    Mind,
    Moment,
    People,
    Person,
    Psyche,
    Roster,
    Seeding,
    Store,
    Thought
  }

  alias TalesForge.Characters.Charisma
  alias TalesForge.Characters.Memory.{Log, Relationships}
  alias TalesForge.Characters.Mind.Store, as: MindStore
  alias TalesForge.Characters.Wisdom

  @typedoc "One pack NPC of a session, read from its character row."
  @type person :: Person.t()

  @typedoc "The character rules of an adventure (`rules/1`)."
  @type rules :: Defaults.rules()

  # -- Sessions and sheets ---------------------------------------------------

  @doc """
  Seeds a new session in the order the session start used before this
  module: the NPCs from the pack, then the session's fronts
  (`TalesForge.World.Fronts.seed_session/1`), then the NPCs at the session's place
  into its world, then the player character (`opts` are the player character
  options). With `npcs_only: true`, only the NPC steps run (no fronts, no
  player character). Returns the session with its world.
  """
  @spec seed_session(TalesForge.Game.Schemas.GameSession.t(), map() | keyword()) ::
          {:ok, TalesForge.Game.Schemas.GameSession.t()} | {:error, term()}
  def seed_session(session, npcs_only: true) do
    with :ok <- Seeding.seed_session(session), do: Roster.refresh_session_world_state(session)
  end

  def seed_session(session, opts) do
    with :ok <- Seeding.seed_session(session),
         :ok <- TalesForge.World.Fronts.seed_session(session),
         {:ok, session} <- Roster.refresh_session_world_state(session),
         :ok <- Store.seed_session(session, opts) do
      {:ok, session}
    end
  end

  @doc "The session's GM characters, read from their rows."
  @spec cast(Ecto.UUID.t() | nil) :: TalesForge.Characters.Cast.t()
  defdelegate cast(session_id), to: Store

  @doc """
  Puts the player character's sheet from its row into the world of one
  session, or of each session in a list.
  """
  @spec put_sheets(session) :: session
        when session:
               TalesForge.Game.Schemas.GameSession.t() | [TalesForge.Game.Schemas.GameSession.t()]
  def put_sheets(sessions),
    do: if(is_list(sessions), do: Store.put_sheets(sessions), else: Store.put_sheet(sessions))

  @doc "Saves an admin's session edit and the player character row together."
  @spec save_session(Ecto.Changeset.t()) ::
          {:ok, TalesForge.Game.Schemas.GameSession.t()} | {:error, term()}
  defdelegate save_session(changeset), to: Store

  @doc "The player character sheet of each session, by session id."
  @spec player_sheets([Ecto.UUID.t()]) :: %{Ecto.UUID.t() => map()}
  defdelegate player_sheets(session_ids), to: Store

  @doc "Puts `sheet` into `world` as its player character when it has none."
  @spec put_world_sheet(map() | nil, map() | nil) :: map() | nil
  defdelegate put_world_sheet(world, sheet), to: Store

  # -- Reading rows ----------------------------------------------------------

  @doc """
  The pack NPCs of one session, by slug, or of a list of sessions, by
  session and slug. With `all: true`, all the characters of one session
  (the player character too), by slug, as `TalesForge.Characters.GameCharacter`s.
  """
  @spec list(Ecto.UUID.t() | [Ecto.UUID.t()], keyword()) :: [person()] | [GameCharacter.t()]
  def list(session_id_or_ids, opts \\ []), do: rows(session_id_or_ids, opts)

  defp rows(session_id, all: true),
    do: session_id |> Store.list_for_session() |> Enum.map(&GameCharacter.from_schema/1)

  defp rows(session_id_or_ids, []), do: People.list(session_id_or_ids)

  @doc "One pack NPC of the session, or nil."
  @spec get(Ecto.UUID.t(), String.t() | nil) :: person() | nil
  defdelegate get(session_id, npc_id), to: People

  @doc "The changeset of an admin's edit of the NPC's whole state."
  @spec change(person(), map()) :: Ecto.Changeset.t()
  defdelegate change(person, runtime_state), to: People, as: :edit_changeset

  @doc "The NPC of a saved character `row`."
  @spec person(TalesForge.Characters.Schemas.GameCharacter.t()) :: person()
  def person(row), do: Person.from_row(row)

  # -- Roster ----------------------------------------------------------------

  @doc "The ids of the NPCs at `location_id`."
  @spec sync_present(Ecto.UUID.t(), String.t()) :: [String.t()]
  defdelegate sync_present(session_id, location_id), to: Roster, as: :sync_present_npcs

  @doc "Puts the NPCs at the session's place into its world and saves the session."
  @spec refresh_world(TalesForge.Game.Schemas.GameSession.t()) ::
          {:ok, TalesForge.Game.Schemas.GameSession.t()} | {:error, Ecto.Changeset.t()}
  defdelegate refresh_world(session), to: Roster, as: :refresh_session_world_state

  @doc "The NPC as a fighter, or nil."
  @spec combat_profile(String.t(), String.t()) :: map() | nil
  defdelegate combat_profile(session_id, npc_id), to: Roster

  @doc "The GM prompt section of the present people, as the player character sees them."
  @spec gm_sections(Ecto.UUID.t(), [String.t()], keyword()) :: String.t()
  defdelegate gm_sections(session_id, npc_ids, opts), to: Roster, as: :format_gm_sections

  @doc """
  The sex of a character definition: `"male"`, `"female"` or nil
  (`TalesForge.Characters.Creation.Sex.of_definition/1`).
  """
  @spec sex(map()) :: String.t() | nil
  defdelegate sex(definition), to: TalesForge.Characters.Creation.Sex, as: :of_definition

  @doc "The NPC Actor sheet of one NPC (`TalesForge.Characters.Sheet.format/3`, decision 0068)."
  @spec sheet(Ecto.UUID.t(), String.t(), keyword()) :: String.t() | nil
  defdelegate sheet(session_id, npc_id, opts),
    to: TalesForge.Characters.Sheet,
    as: :format

  # -- The turn --------------------------------------------------------------

  @doc """
  Adds the character steps of a turn to `multi`, in this order: the NPC
  ticks, the characters (`turn.cast`, or the cast read from the rows) and
  the end of the scene from `turn.events`.
  `turn` has `:session_id`, `:sim` and `:events`.
  """
  @spec persist_turn(Ecto.Multi.t(), map()) :: Ecto.Multi.t()
  def persist_turn(multi, %{session_id: id} = turn) do
    multi
    |> Initiative.persist_tick_multi(id, turn.sim)
    |> Store.write_multi(Map.get_lazy(turn, :cast, fn -> Store.cast(id) end))
    |> Store.end_scene_multi(Log.scene_end(turn.events))
  end

  @doc """
  The NPC Intentions of a finished turn. `heard` has `:session_id`,
  `:world_state`, `:handler`, `:raw_action` and `:world_before`.
  """
  @spec intentions(map()) :: [TalesForge.Game.Intention.t()]
  def intentions(heard), do: Intentions.intentions(struct!(Intentions.Turn, heard))

  @doc """
  Character memory after a saved turn. `moment` has `:session_id`,
  `:turn_number`, `:actor`, `:events` and `:world`.
  """
  @spec after_turn(map()) :: :ok
  def after_turn(moment), do: Log.on_turn(struct!(Moment, moment))

  @doc "The player character's thought about a saved turn (`after_turn/1`), or nil."
  @spec thought(map()) :: map() | nil
  def thought(moment), do: Thought.for_turn(struct!(Moment, moment))

  @doc "The play stream entry of a turn's thought."
  @spec thought_entry(String.t(), map()) :: map()
  defdelegate thought_entry(turn_id, thought), to: Thought, as: :entry

  @doc "The NPCs as the world tick sees them."
  @spec sim_people(Ecto.UUID.t()) :: [map()]
  defdelegate sim_people(session_id), to: Initiative

  @doc "Moves the NPC's concern on by `delta_ticks`."
  @spec adjust_concern(Ecto.UUID.t(), String.t(), integer()) :: :ok | {:ok, map()}
  defdelegate adjust_concern(session_id, npc_id, delta_ticks), to: Initiative

  @doc "Changes the NPC's relationship score toward the player character by `delta`."
  @spec bump_relationship(Ecto.UUID.t(), String.t(), number()) :: {:ok, number()}
  defdelegate bump_relationship(session_id, npc_id, delta), to: Relationships, as: :bump

  @spec relationship_score(Ecto.UUID.t() | nil, Ecto.UUID.t() | nil) :: float()
  defdelegate relationship_score(holder_id, target_id), to: Relationships, as: :score

  @spec starting_trust(term()) :: float()
  defdelegate starting_trust(cha), to: Charisma

  @spec charisma_cue(term()) :: String.t()
  defdelegate charisma_cue(cha), to: Charisma, as: :cue

  @spec wis_tell_section(map()) :: String.t() | nil
  defdelegate wis_tell_section(context), to: Wisdom, as: :place_section

  @spec wis_gm_section(map()) :: String.t() | nil
  defdelegate wis_gm_section(context), to: Wisdom, as: :gm_section

  @doc "Marks the NPC's initiative as spoken and returns its payload, or `:none`."
  @spec speak_up(Ecto.UUID.t(), String.t(), integer() | nil) ::
          {:ok, Initiative.payload()} | :none
  defdelegate speak_up(session_id, npc_id, world_tick), to: Initiative

  @doc "Sends an initiative payload to the session's play page."
  @spec broadcast_initiative(Ecto.UUID.t(), Initiative.payload()) :: :ok
  defdelegate broadcast_initiative(session_id, payload), to: Initiative, as: :broadcast

  @doc false
  @spec ocean_source(map()) :: map()
  defdelegate ocean_source(definition), to: Psyche

  # -- Mind ------------------------------------------------------------------

  @doc """
  Reads a character's persisted state and computes `Mind.step/2` without writing
  to the database. Returns `nil` when the game has no such character.
  """
  @spec compute_mind(Ecto.UUID.t(), String.t(), Mind.move()) :: {Mind.deltas(), String.t()} | nil
  defdelegate compute_mind(game_id, character_id, move), to: MindStore, as: :compute

  @doc """
  Persists `Mind.step/2` deltas onto the character's relationship fact,
  `characters.mood` and `characters.runtime`. Idempotent per turn number.
  """
  @spec apply_mind_deltas(Ecto.UUID.t(), String.t(), Mind.deltas()) :: :ok
  defdelegate apply_mind_deltas(game_id, character_id, deltas),
    to: MindStore,
    as: :apply_deltas

  @doc "The closed set of gut-reaction tags (`TalesForge.Characters.Mind.tags/0`)."
  @spec mind_tags() :: [String.t()]
  defdelegate mind_tags(), to: Mind, as: :tags

  @doc "One plain-English observation for the player's dossier on a sharp trust shift, or nil."
  @spec mind_observation(Mind.deltas(), String.t()) :: String.t() | nil
  defdelegate mind_observation(deltas, name), to: Mind, as: :observation

  # -- Memory ----------------------------------------------------------------

  @doc "Per character: interests and row count per memory tier."
  @spec memory_overview(Ecto.UUID.t()) :: [map()]
  defdelegate memory_overview(session_id), to: Log, as: :overview

  # -- Rules and defaults ----------------------------------------------------

  @doc "The character rules of the adventure."
  @spec rules(String.t() | nil) :: rules()
  defdelegate rules(adventure_id), to: Defaults

  @doc "The defaults (skills, stats, OCEAN) that `inputs` give under `rules`."
  @spec derive_defaults(Defaults.inputs(), rules(), integer()) :: map()
  defdelegate derive_defaults(inputs, rules, seed), to: Defaults, as: :derive

  @doc "The seed of a character's defaults in a session."
  @spec seed_defaults(String.t() | nil, String.t()) :: non_neg_integer()
  defdelegate seed_defaults(session_id, character_key), to: Defaults, as: :seed

  @doc "The item catalogue, `priv/characters/items.json` (`TalesForge.Characters.Creation.Kit.catalogue/0`)."
  @spec item_catalogue() :: [map()]
  defdelegate item_catalogue(), to: TalesForge.Characters.Creation.Kit, as: :catalogue

  # -- Bookmarks -------------------------------------------------------------

  @doc """
  The session's player character id, the ids of its marked turns and its
  bookmarks. No character gives `{nil, MapSet.new(), []}`.
  """
  @spec bookmarks(Ecto.UUID.t()) :: {Ecto.UUID.t() | nil, MapSet.t(String.t()), [map()]}
  def bookmarks(session_id), do: session_id |> Bookmarks.character_id() |> marks()

  defp marks(nil), do: {nil, MapSet.new(), []}
  defp marks(id), do: {id, Bookmarks.marked_ids(id), Bookmarks.list(id)}

  @doc """
  Marks the GM passage of `turn_id`, or unmarks it, and returns the
  character's bookmarks after the change.
  """
  @spec toggle_bookmark(Ecto.UUID.t(), String.t()) ::
          {:ok, :added | :removed, TalesForge.Game.Schemas.Turn.t(), [map()]}
          | {:error, :not_found}
  def toggle_bookmark(character_id, turn_id) do
    with {:ok, state, turn} <- Bookmarks.toggle(character_id, turn_id),
         do: {:ok, state, turn, Bookmarks.list(character_id)}
  end

  @doc "The marked turn `turn_id` of the character."
  @spec bookmark(Ecto.UUID.t(), String.t()) ::
          {:ok, TalesForge.Game.Schemas.Turn.t()} | {:error, :not_found}
  defdelegate bookmark(character_id, turn_id), to: Bookmarks, as: :fetch_marked
end
