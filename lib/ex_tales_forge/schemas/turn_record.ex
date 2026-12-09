defmodule TalesForge.Schemas.TurnRecord do
  @moduledoc """
  Ecto schema: what one turn was made of, written with the turn
  (`TalesForge.TurnRecords`).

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

    belongs_to :game_session, TalesForge.Schemas.GameSession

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
