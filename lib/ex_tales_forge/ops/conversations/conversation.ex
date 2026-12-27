defmodule TalesForge.Ops.Conversations.Conversation do
  @moduledoc false
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}

  @lines_per_character 6

  @spec lines_per_character() :: pos_integer()
  def lines_per_character, do: @lines_per_character

  @statuses ~w(running finished failed)
  @stop_reasons ~w(talk_ended line_limit spend_cap error)

  @type t :: %__MODULE__{}

  schema "conversations" do
    field :adventure_id, :string
    field :scenario, :map
    field :setups, :map
    field :prompts, {:array, :map}, default: []
    field :lines, {:array, :map}, default: []
    field :status, :string
    field :stop_reason, :string
    field :error, :string
    field :finished_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @fields ~w(adventure_id scenario setups prompts lines status stop_reason error finished_at)a

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(conversation, attrs) do
    conversation
    |> cast(attrs, @fields)
    |> validate_required([:adventure_id, :scenario, :setups, :status])
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:stop_reason, @stop_reasons)
  end
end
