defmodule TalesForge.Ops.Conversations.Round do
  @moduledoc false
  use Ecto.Schema
  import Ecto.Changeset

  alias TalesForge.Ops.Conversations.Conversation
  alias TalesForge.Ops.Conversations.SetupVersion

  @primary_key {:id, :binary_id, autogenerate: true}

  @choices ~w(left right both_bad)
  @agreements ~w(agreed disagreed tie not_counted)

  @type t :: %__MODULE__{}

  schema "conversation_rounds" do
    field :adventure_id, :string
    field :character_a_id, :string
    field :character_b_id, :string
    field :choice, :string
    field :agreement, :string
    field :note, :string
    field :chosen_at, :utc_datetime

    belongs_to :setup_version_a, SetupVersion, type: :binary_id
    belongs_to :setup_version_b, SetupVersion, type: :binary_id
    belongs_to :left_conversation, Conversation, type: :binary_id
    belongs_to :right_conversation, Conversation, type: :binary_id
    belongs_to :winner_setup_version, SetupVersion, type: :binary_id

    timestamps(type: :utc_datetime)
  end

  @fields ~w(
    adventure_id character_a_id character_b_id
    setup_version_a_id setup_version_b_id
    left_conversation_id right_conversation_id
    choice winner_setup_version_id agreement note chosen_at
  )a

  @required ~w(
    adventure_id character_a_id character_b_id
    setup_version_a_id setup_version_b_id
    left_conversation_id right_conversation_id
  )a

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(round, attrs) do
    round
    |> cast(attrs, @fields)
    |> validate_required(@required)
    |> validate_inclusion(:choice, @choices)
    |> validate_inclusion(:agreement, @agreements)
  end

  @spec choices() :: [String.t()]
  def choices, do: @choices

  @spec status(t(), map(), map()) :: String.t()
  def status(%__MODULE__{choice: choice}, _left, _right) when is_binary(choice), do: "compared"

  def status(_round, left, right) do
    cond do
      conversation_failed?(left) or conversation_failed?(right) -> "failed"
      left.status == "running" or right.status == "running" -> "running"
      true -> "ready"
    end
  end

  @spec failure_reason(map(), map()) :: String.t() | nil
  def failure_reason(left, right) do
    case Enum.find([left, right], &conversation_failed?/1) do
      nil -> nil
      %{stop_reason: "spend_cap"} -> "The daily spend cap was reached."
      %{error: error} when is_binary(error) and error != "" -> error
      _ -> "A conversation failed."
    end
  end

  @spec agreement(String.t(), integer() | nil, integer() | nil) :: String.t()
  def agreement("both_bad", _left, _right), do: "not_counted"
  def agreement(_choice, nil, _right), do: "not_counted"
  def agreement(_choice, _left, nil), do: "not_counted"
  def agreement(_choice, score, score), do: "tie"
  def agreement("left", left, right) when left > right, do: "agreed"
  def agreement("right", left, right) when right > left, do: "agreed"
  def agreement(_choice, _left, _right), do: "disagreed"

  defp conversation_failed?(%{status: "failed"}), do: true
  defp conversation_failed?(%{stop_reason: "spend_cap"}), do: true
  defp conversation_failed?(_conversation), do: false
end
