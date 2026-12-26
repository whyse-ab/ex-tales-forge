defmodule TalesForge.Game.Schemas.GameSession do
  @moduledoc """
  Ecto schema: a game session and its `world_state` map (location, present
  NPCs, clock). The player character is in memory under
  `world_state["character"]` but is stored only in its `characters` row
  (`TalesForge.Game.Schemas.WorldState`); the GM characters' wounds and moods are
  on their rows only (`TalesForge.Characters.cast/1`).
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "game_sessions" do
    field :name, :string
    field :status, :string, default: "active"
    field :world_state, TalesForge.Game.Schemas.WorldState, default: %{}
    field :world_clock, :utc_datetime
    # Who may open the session: the draft owner key of its player (GitHub
    # login, X player id or "reviewer:<id>"). Nil for older sessions: team only.
    field :owner, :string

    has_many :turns, TalesForge.Game.Schemas.Turn
    has_many :scenes, TalesForge.World.Schemas.Scene
    has_many :front_instances, TalesForge.World.Schemas.FrontInstance
    has_many :session_events, TalesForge.Game.Schemas.SessionEvent
    has_many :characters, TalesForge.Characters.Schemas.GameCharacter

    timestamps(type: :utc_datetime)
  end

  def changeset(session, attrs) do
    session
    |> cast(attrs, [:name, :status, :world_state, :world_clock, :owner])
    |> validate_required([:name])
    |> validate_inclusion(:status, ["active", "paused", "completed", "dead"])
  end
end

defmodule TalesForge.Game.Schemas.Turn do
  @moduledoc """
  Ecto schema: one played turn (player action, narrative, mechanical resolution).

  `founder` is the email of the signed-in founder who played the turn. It is
  nil for bot turns (the playtest runner) and for turns before the work log.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @typedoc "One played turn."
  @type t :: %__MODULE__{}

  schema "turns" do
    field :turn_number, :integer
    field :player_action, :string
    field :narrative, :string
    field :mechanical_resolution, :map, default: %{}
    # Board card 845b6b15: the player character's thought (`TalesForge.Characters.thought/1`).
    field :thought, :map
    field :founder, :string

    belongs_to :game_session, TalesForge.Game.Schemas.GameSession

    timestamps(type: :utc_datetime, updated_at: false)
  end

  @doc "The changeset of a new turn: its session, number and the player's action are required."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(turn, attrs) do
    turn
    |> cast(attrs, [
      :game_session_id,
      :turn_number,
      :player_action,
      :narrative,
      :mechanical_resolution,
      :founder
    ])
    |> validate_required([:game_session_id, :turn_number, :player_action])
    |> unique_constraint([:game_session_id, :turn_number])
  end
end

defmodule TalesForge.Game.Schemas.TurnRecord do
  @moduledoc """
  Ecto schema: what one turn was made of, written with the turn
  (`TalesForge.Game.Records`).

  `gm_prompt` is `%{"messages" => [%{"role" => ..., "content" => ...}]}`, the
  messages the GM got. `npc_purses` maps each character's slug to
  `%{"location_id" => ..., "coins" => ...}` after the turn.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @typedoc "One turn record."
  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "turn_records" do
    field :turn_number, :integer
    field :gm_prompt, :map, default: %{}
    field :npc_purses, :map, default: %{}

    belongs_to :game_session, TalesForge.Game.Schemas.GameSession

    timestamps(type: :utc_datetime, updated_at: false)
  end

  @doc "The changeset of a turn record: its session and turn number are required."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(record, attrs) do
    record
    |> cast(attrs, [:game_session_id, :turn_number, :gm_prompt, :npc_purses])
    |> validate_required([:game_session_id, :turn_number])
    |> unique_constraint([:game_session_id, :turn_number])
  end
end

defmodule TalesForge.Game.Schemas.SessionEvent do
  @moduledoc """
  Ecto schema: an event in a game session's log. `player_aware: false` events (GM reasoning, world facts) are never shown to the player.

  `turn_number` is the turn that wrote the event (nil for events that were written before the turn number was stored). Zero-tick turns share a `tick`, so the turn number is the key that tells their events apart.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "session_events" do
    field :kind, :string
    field :actor, :string
    field :player_aware, :boolean, default: true
    field :tick, :integer
    field :turn_number, :integer
    field :location_id, :string
    field :payload, :map, default: %{}

    belongs_to :game_session, TalesForge.Game.Schemas.GameSession

    timestamps(type: :utc_datetime, updated_at: false)
  end

  def changeset(event, attrs) do
    event
    |> cast(attrs, [
      :game_session_id,
      :kind,
      :actor,
      :player_aware,
      :tick,
      :turn_number,
      :location_id,
      :payload
    ])
    |> validate_required([:game_session_id, :kind, :tick])
  end
end
