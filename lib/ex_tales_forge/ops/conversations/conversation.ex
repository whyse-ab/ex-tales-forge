defmodule TalesForge.Ops.Conversations.Conversation do
  @moduledoc false
  use Ecto.Schema
  import Ecto.Changeset

  alias TalesForge.Ops.Conversations.Round
  alias TalesForge.Ops.Conversations.SetupVersion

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
    field :judge_score, :integer
    field :judge_reason, :string
    field :git_sha, :string

    belongs_to :round, Round, type: :binary_id
    belongs_to :setup_version, SetupVersion, type: :binary_id

    timestamps(type: :utc_datetime)
  end

  @fields ~w(
    adventure_id scenario setups prompts lines status stop_reason error
    finished_at round_id setup_version_id judge_score judge_reason git_sha
  )a

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(conversation, attrs) do
    conversation
    |> cast(attrs, @fields)
    |> validate_required([:adventure_id, :scenario, :setups, :status])
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:stop_reason, @stop_reasons)
    |> validate_inclusion(:judge_score, 1..5)
  end
end
