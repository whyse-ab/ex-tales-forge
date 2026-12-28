defmodule TalesForge.Ops.Conversations.SetupVersion do
  @moduledoc false
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}

  @type t :: %__MODULE__{}

  schema "conversation_setup_versions" do
    field :adventure_id, :string
    field :character_a_id, :string
    field :character_b_id, :string
    field :name, :string
    field :authored, :boolean, default: false
    field :entries, :map

    timestamps(type: :utc_datetime)
  end

  @fields ~w(adventure_id character_a_id character_b_id name authored entries)a

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(version, attrs) do
    version
    |> cast(attrs, @fields)
    |> validate_required([:adventure_id, :character_a_id, :character_b_id, :name, :entries])
  end

  @spec pair(String.t(), String.t()) :: {String.t(), String.t()}
  def pair(a, b) when a <= b, do: {a, b}
  def pair(a, b), do: {b, a}
end
