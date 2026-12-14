defmodule TalesForge.Accounts.Players.Player do
  @moduledoc """
  Ecto schema: a player who signs in with X. The X user id is the key. The row
  keeps the handle for the admin list. It keeps no email address and no token.
  The database still has an unused `confirmed_email_domain` column; this
  schema does not map it.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}

  @statuses ~w(admitted waitlisted revoked)
  # org_user_id and email_domain are historical; new admits use x_user_id or admin.
  @reasons ~w(org_user_id email_domain x_user_id admin)

  @type t :: %__MODULE__{}

  schema "players" do
    field :status, :string, default: "waitlisted"
    field :x_user_id, :string
    field :x_username, :string
    field :admit_reason, :string
    field :admitted_at, :utc_datetime
    field :admitted_by, :string

    timestamps(type: :utc_datetime)
  end

  @doc "Casts and checks the fields of a player."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(player, attrs) do
    player
    |> cast(attrs, [
      :status,
      :x_user_id,
      :x_username,
      :admit_reason,
      :admitted_at,
      :admitted_by
    ])
    |> validate_required([:status, :x_user_id])
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:admit_reason, @reasons)
    |> unique_constraint(:x_user_id)
  end
end
