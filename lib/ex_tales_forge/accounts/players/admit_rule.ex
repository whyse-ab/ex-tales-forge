defmodule TalesForge.Accounts.Players.AdmitRule do
  @moduledoc """
  Ecto schema: one rule that lets a new X player in at once. `kind` is
  `x_user_id` (the player's X id). The rules are data; the code holds no ids.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}

  @kinds ~w(x_user_id)

  @type t :: %__MODULE__{}

  schema "player_admit_rules" do
    field :kind, :string
    field :value, :string
    field :note, :string

    timestamps(type: :utc_datetime)
  end

  @doc "The rule kinds, in the order the admit check tries them."
  @spec kinds() :: [String.t()]
  def kinds, do: @kinds

  @doc "Casts and checks a rule. The value is trimmed and lower-cased."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(rule, attrs) do
    rule
    |> cast(attrs, [:kind, :value, :note])
    |> validate_required([:kind, :value])
    |> validate_inclusion(:kind, @kinds)
    |> update_change(:value, &(&1 |> String.trim() |> String.downcase()))
    |> unique_constraint([:kind, :value])
  end
end
