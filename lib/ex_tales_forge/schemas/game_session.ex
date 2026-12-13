defmodule TalesForge.Schemas.GameSession do
  @moduledoc """
  Ecto schema: a game session and its `world_state` map (location, present
  NPCs, clock). The player character is in memory under
  `world_state["character"]` but is stored only in its `characters` row
  (`TalesForge.Schemas.WorldState`); the GM characters' wounds and moods are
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
    field :world_state, TalesForge.Schemas.WorldState, default: %{}
    field :world_clock, :utc_datetime
    # Who may open the session: the draft owner key of its player (GitHub
    # login, X player id or "reviewer:<id>"). Nil for older sessions: team only.
    field :owner, :string

    has_many :turns, TalesForge.Schemas.Turn
    has_many :scenes, TalesForge.World.Schemas.Scene
    has_many :front_instances, TalesForge.World.Schemas.FrontInstance
    has_many :session_events, TalesForge.Schemas.SessionEvent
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
