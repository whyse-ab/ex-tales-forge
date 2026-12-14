defmodule TalesForge.Characters.Schemas.Concern do
  @moduledoc "Embedded: one thing a character is worried about or working towards (at most three per character)."

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  @statuses ~w(open resolved dropped)

  embedded_schema do
    field :text, :string
    field :focus, :string
    field :priority, :integer, default: 5
    field :since_tick, :integer
    field :status, :string, default: "open"
    field :blocked_by, :string
  end

  def changeset(concern, attrs) do
    concern
    |> cast(attrs, [:text, :focus, :priority, :since_tick, :status, :blocked_by])
    |> validate_required([:text, :priority, :status])
    |> validate_number(:priority, greater_than_or_equal_to: 1, less_than_or_equal_to: 10)
    |> validate_inclusion(:status, @statuses)
  end
end

defmodule TalesForge.Characters.Schemas.Ocean do
  @moduledoc "Embedded: the five OCEAN traits, 0–10 each, fixed for the session. Missing traits default to 5."

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  @fields ~w(openness conscientiousness extraversion agreeableness neuroticism)a

  embedded_schema do
    for f <- @fields, do: field(f, :integer, default: 5)
  end

  def changeset(ocean, attrs) do
    ocean
    |> cast(attrs, @fields)
    |> validate_required(@fields)
    |> then(fn cs ->
      Enum.reduce(
        @fields,
        cs,
        &validate_number(&2, &1, greater_than_or_equal_to: 0, less_than_or_equal_to: 10)
      )
    end)
  end
end

defmodule TalesForge.Characters.Schemas.Stats do
  @moduledoc "Embedded: the six ability scores. NPCs default to 10, so one roll formula serves both."

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  @fields ~w(str dex con int wis cha)a

  embedded_schema do
    for f <- @fields, do: field(f, :integer, default: 10)
  end

  def changeset(stats, attrs) do
    cs = stats |> cast(attrs, @fields) |> validate_required(@fields)
    Enum.reduce(@fields, cs, &validate_number(&2, &1, greater_than_or_equal_to: 1))
  end

  @doc "Converts a sheet map (`\"STR\" => 12`, …) into changeset params (`str: 12`, …)."
  def from_sheet(sheet) when is_map(sheet) do
    Map.new(@fields, fn f ->
      key = f |> Atom.to_string() |> String.upcase()
      {f, Map.get(sheet, key, Map.get(sheet, Atom.to_string(f), 10))}
    end)
  end

  def from_sheet(_), do: from_sheet(%{})
end

defmodule TalesForge.Characters.Schemas.GameCharacter do
  @moduledoc """
  Ecto schema: one character in a game session, player character or NPC alike.
  The `controller` (`player`, `gm` or `bot`) is the only difference.

  Characters live per session for now; `owner_player_id` is ready for a
  character that belongs to a player and carries over. `definition` is an
  immutable copy of the authored source; `origin` says where it came from.
  `lifetime` says how long the row lives: `:persistent` (the default) or
  `:scene`, for a minor foe whose row is removed when its scene ends
  (`TalesForge.Characters.Store.end_scene_multi/2`, the only code that reads it).
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias TalesForge.Characters.Levers
  alias TalesForge.Characters.Schemas.{Concern, Ocean, Stats}
  alias TalesForge.Schemas.GameCharacter.InventoryItem

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @controllers ~w(player gm bot)
  @vitalities ~w(ok hurt down dead)
  @lifetimes [:persistent, :scene]

  @type t :: %__MODULE__{}

  schema "characters" do
    field :slug, :string
    field :controller, :string
    field :controller_ref, :string
    field :owner_player_id, :string
    field :origin, :map, default: %{}
    field :definition, :map, default: %{}

    field :name, :string
    field :race, :string
    field :role, :string
    field :location_id, :string

    embeds_one :stats, Stats, on_replace: :update
    field :skills, :map, default: %{}
    embeds_one :ocean, Ocean, on_replace: :update
    field :maslow_level, :string
    field :maslow_since_tick, :integer
    embeds_many :concerns, Concern, on_replace: :delete
    embeds_many :inventory, InventoryItem, on_replace: :delete
    field :coins, :map, default: %{}

    field :wounds, :integer, default: 0
    field :wound_max, :integer, default: 3
    field :vitality, :string, default: "ok"
    field :learning_points, :map, default: %{}
    field :learning_failures, :map, default: %{}
    # Sheet keys a character may lack (nil: the sheet has no such key).
    field :class, :string
    field :creation, :map
    field :reflecting, {:array, :string}
    field :improved_since_rest, {:array, :string}

    field :mood, :string
    field :runtime, :map, default: %{}
    # Board card 845b6b15: the world tick of the last memory compression.
    # Written only by `TalesForge.Characters.Memory.Compression`, never mirrored.
    field :memory_compressed_tick, :integer

    field :lifetime, Ecto.Enum, values: @lifetimes, default: :persistent

    field :lock_version, :integer, default: 1

    belongs_to :game_session, TalesForge.Turn.Schemas.GameSession
    has_many :memories, TalesForge.Characters.Memory.Entry, foreign_key: :character_id

    timestamps(type: :utc_datetime)
  end

  @doc "The allowed controllers."
  def controllers, do: @controllers

  @fields ~w(game_session_id slug controller controller_ref owner_player_id origin definition
             name race role location_id skills maslow_level maslow_since_tick coins wounds
             wound_max vitality learning_points learning_failures class creation reflecting
             improved_since_rest mood runtime lifetime)a

  def changeset(character, attrs) do
    character
    |> cast(attrs, @fields)
    |> cast_embed(:stats)
    |> cast_embed(:ocean)
    |> cast_embed(:concerns)
    |> cast_embed(:inventory)
    |> validate_required([:game_session_id, :slug, :controller, :name, :maslow_level])
    |> validate_inclusion(:controller, @controllers)
    |> validate_inclusion(:maslow_level, Levers.maslow_levels())
    |> validate_inclusion(:vitality, @vitalities)
    |> validate_number(:wounds, greater_than_or_equal_to: 0)
    |> validate_number(:wound_max, greater_than: 0)
    |> validate_concern_count()
    |> unique_constraint([:game_session_id, :slug])
    |> check_constraint(:controller, name: :characters_controller_check)
    |> check_constraint(:maslow_level, name: :characters_maslow_level_check)
    |> optimistic_lock(:lock_version)
  end

  defp validate_concern_count(changeset) do
    concerns = get_field(changeset, :concerns) || []

    if length(concerns) > Levers.max_concerns() do
      add_error(changeset, :concerns, "at most %{count} concerns", count: Levers.max_concerns())
    else
      changeset
    end
  end
end

defmodule TalesForge.Characters.Memory.Entry do
  @moduledoc """
  Ecto schema: one character's own, personality-filtered view of an event.
  The event itself lives once in the shared `session_events` table; several
  characters can remember it differently (felt, salience, secret).
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @kinds ~w(memory promise reaction fact relationship)
  @tiers ~w(working short long faded fact)

  @type t :: %__MODULE__{}

  schema "character_memories" do
    field :kind, :string
    field :text, :string
    field :felt, :string
    field :salience, :float, default: 0.5
    field :secret, :boolean, default: false
    field :tick, :integer
    # Board card fc3c9371: the tier, the ids the memory is about (people,
    # places, items) and the weight from the character's interests.
    field :tier, :string, default: "short"
    field :about, {:array, :string}, default: []
    field :weight, :float, default: 1.0
    # Board card 845b6b15: the character's belief from compression; it can be wrong.
    field :belief, :string
    # Issue 853: a `relationship` fact is the holder's score toward the target.
    # Its tier is `fact`, so no memory flow (recall, compression) reads it.
    field :score, :float

    belongs_to :character, TalesForge.Characters.Schemas.GameCharacter
    belongs_to :target_character, TalesForge.Characters.Schemas.GameCharacter
    belongs_to :session_event, TalesForge.Turn.Schemas.SessionEvent

    timestamps(type: :utc_datetime, updated_at: false)
  end

  @doc "The allowed memory kinds."
  def kinds, do: @kinds

  @doc "The allowed memory tiers."
  def tiers, do: @tiers

  def changeset(memory, attrs) do
    memory
    |> cast(attrs, [
      :character_id,
      :target_character_id,
      :session_event_id,
      :kind,
      :text,
      :felt,
      :salience,
      :secret,
      :tick,
      :tier,
      :about,
      :weight,
      :belief,
      :score
    ])
    |> validate_required([:character_id, :kind, :text])
    |> validate_inclusion(:kind, @kinds)
    |> validate_inclusion(:tier, @tiers)
    |> validate_number(:weight, greater_than_or_equal_to: 0.0)
    |> validate_number(:salience, greater_than_or_equal_to: 0.0, less_than_or_equal_to: 1.0)
    |> assoc_constraint(:character)
    |> assoc_constraint(:target_character)
    |> check_constraint(:kind, name: :character_memories_kind_check)
    |> check_constraint(:tier, name: :character_memories_tier_check)
  end
end
