defmodule TalesForge.Players do
  @moduledoc """
  Players who sign in with X, and who may play.

  At each sign-in, `sign_in/1` stores the player by X user id. An admitted
  player stays admitted until an admin revokes the player. A new or
  waitlisted player is checked against the admit rules
  (`TalesForge.Players.AdmitRule`); a match admits the player at once, and
  no match puts the player on the waitlist. An admin can approve a
  waitlisted player with one click (`approve/2`).
  """

  import Ecto.Query, only: [order_by: 2]

  alias TalesForge.Players.{AdmitRule, Player, Profile}
  alias TalesForge.Repo

  @doc "Stores the player of `profile` and admits or waitlists a new or waitlisted player. A revoked player gets `{:error, :revoked}`."
  @spec sign_in(Profile.t()) :: {:ok, Player.t()} | {:error, :revoked | Ecto.Changeset.t()}
  def sign_in(%Profile{x_user_id: id} = profile) do
    case Repo.get_by(Player, x_user_id: id) || %Player{x_user_id: id} do
      %Player{status: "revoked"} ->
        {:error, :revoked}

      player ->
        attrs = Map.merge(profile_attrs(profile), admit(player.status, profile))
        player |> Player.changeset(attrs) |> Repo.insert_or_update()
    end
  end

  defp profile_attrs(%Profile{} = profile) do
    %{
      x_username: profile.x_username,
      x_name: profile.x_name,
      confirmed_email_domain: profile.email_domain
    }
  end

  defp admit("admitted", _profile), do: %{}

  defp admit(_status, profile) do
    case admit_reason(profile, Repo.all(AdmitRule)) do
      nil -> %{status: "waitlisted"}
      reason -> admitted(reason, "rule")
    end
  end

  defp admitted(reason, by),
    do: %{status: "admitted", admit_reason: reason, admitted_at: now(), admitted_by: by}

  @doc """
  The kind of the first rule that matches `profile`, or nil. The kinds are
  tried in the order of `TalesForge.Players.AdmitRule.kinds/0`.

      iex> profile = %TalesForge.Players.Profile{x_user_id: "7", x_username: "a", email_domain: "whyse.se"}
      iex> rules = [%TalesForge.Players.AdmitRule{kind: "email_domain", value: "whyse.se"}]
      iex> TalesForge.Players.admit_reason(profile, rules)
      "email_domain"
      iex> TalesForge.Players.admit_reason(profile, [])
      nil
  """
  @spec admit_reason(Profile.t(), [AdmitRule.t()]) :: String.t() | nil
  def admit_reason(%Profile{} = profile, rules) do
    Enum.find(AdmitRule.kinds(), fn kind ->
      values = candidates(kind, profile)
      Enum.any?(rules, &(&1.kind == kind and &1.value in values))
    end)
  end

  defp candidates("x_user_id", profile), do: [profile.x_user_id]
  defp candidates("org_user_id", profile), do: profile.affiliation_ids
  defp candidates("email_domain", profile), do: List.wrap(profile.email_domain)

  @doc "The admitted player with `id`, or nil."
  @spec get_admitted(term()) :: Player.t() | nil
  def get_admitted(id) do
    case get(id) do
      %Player{status: "admitted"} = player -> player
      _ -> nil
    end
  end

  @doc "The player with `id`, or nil (also for an id that is not a UUID)."
  @spec get(term()) :: Player.t() | nil
  def get(id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> Repo.get(Player, uuid)
      :error -> nil
    end
  end

  @doc "All players for the admin page: the waitlist first, then the newest."
  @spec list_for_admin() :: [Player.t()]
  def list_for_admin do
    Player
    |> order_by(desc: :updated_at)
    |> Repo.all()
    |> Enum.sort_by(&(&1.status != "waitlisted"))
  end

  @doc "Admits the player with `id` at once (reason `admin`); `by` is the admin."
  @spec approve(term(), String.t()) :: {:ok, Player.t()} | {:error, term()}
  def approve(id, by), do: update(id, admitted("admin", by))

  @doc "Revokes the player with `id`: the next request of that player is refused."
  @spec revoke(term()) :: {:ok, Player.t()} | {:error, term()}
  def revoke(id), do: update(id, %{status: "revoked"})

  defp update(id, attrs) do
    case get(id) do
      nil -> {:error, :not_found}
      player -> player |> Player.changeset(attrs) |> Repo.update()
    end
  end

  defp now, do: DateTime.truncate(DateTime.utc_now(), :second)
end
