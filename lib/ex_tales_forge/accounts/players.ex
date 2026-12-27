defmodule TalesForge.Accounts.Players.Profile do
  @moduledoc """
  What X tells us at sign-in (`TalesForge.Accounts.PlayerAuth.X`): the X user id and
  the handle. No email is requested or stored.
  """

  @enforce_keys [:x_user_id, :x_username]
  defstruct [:x_user_id, :x_username]

  @type t :: %__MODULE__{
          x_user_id: String.t(),
          x_username: String.t()
        }
end

defmodule TalesForge.Accounts.Players do
  alias TalesForge.Accounts.ReviewerAuth.Boot
  alias TalesForge.Accounts.ReviewerCodes

  @moduledoc """
  Players who sign in with X, and who may play.

  At each sign-in, `sign_in/1` stores the player by X user id. An admitted
  player stays admitted until an admin revokes the player. A new or
  waitlisted player is checked against the admit rules
  (`TalesForge.Accounts.Players.AdmitRule`); a match admits the player at once, and
  no match puts the player on the waitlist. An admin can approve a
  waitlisted player with one click (`approve/2`).

  `delete/1` removes a player and everything tied to the player (the privacy
  page promises this within 30 days of a request).
  """

  import Ecto.Query, only: [from: 2, order_by: 2]

  alias TalesForge.Accounts.Players.{AdmitRule, Player, Profile}
  alias TalesForge.Characters.Drafts.StoredDraft
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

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
    %{x_username: profile.x_username}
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
  tried in the order of `TalesForge.Accounts.Players.AdmitRule.kinds/0`.

      iex> profile = %TalesForge.Accounts.Players.Profile{x_user_id: "7", x_username: "a"}
      iex> rules = [%TalesForge.Accounts.Players.AdmitRule{kind: "x_user_id", value: "7"}]
      iex> TalesForge.Accounts.Players.admit_reason(profile, rules)
      "x_user_id"
      iex> TalesForge.Accounts.Players.admit_reason(profile, [])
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

  @doc """
  Deletes the player with `id` (a UUID, or an X handle) and everything tied to
  the player, in one transaction:

    * the game sessions the player owns, with their turns, scenes, session
      events, characters, memories, bookmarks and canon decisions (database
      cascade);
    * the AI-call records of those sessions and of the player's drafts;
    * the queued and finished Oban jobs of those sessions (they hold what the
      player typed);
    * the player's character drafts and any characters keyed to the player;
    * the admit rules for the player's X id, and the player row itself.

  Other players' data is not touched. Returns `{:ok, summary}` with the number
  of rows removed per kind, or `{:error, :not_found}`. Run it from a release
  with `bin/ex_tales_forge rpc 'TalesForge.Accounts.Players.delete("<id or handle>")'`,
  or from the admin players page.
  """
  @spec delete(String.t()) :: {:ok, map()} | {:error, :not_found}
  def delete(id_or_handle) do
    case find(id_or_handle) do
      nil -> {:error, :not_found}
      player -> Repo.transaction(fn -> erase(player) end)
    end
  end

  defp find(key) do
    get(key) || Repo.get_by(Player, x_username: String.trim_leading(to_string(key), "@"))
  end

  defp erase(%Player{id: id, x_user_id: x_user_id} = player) do
    session_ids = Repo.all(from(s in GameSession, where: s.owner == ^id, select: s.id))
    owned_drafts = from(d in StoredDraft, where: d.owner == ^id)
    draft_ids = Repo.all(from(d in owned_drafts, select: d.id))
    string_ids = Enum.map(session_ids, &to_string/1)

    {calls, _} =
      Repo.delete_all(
        from(c in AICall, where: c.game_session_id in ^session_ids or c.draft_id in ^draft_ids)
      )

    {jobs, _} =
      Repo.delete_all(
        from(j in Oban.Job, where: fragment("?->>'session_id'", j.args) in ^string_ids)
      )

    {characters, _} = Repo.delete_all(from(c in GameCharacter, where: c.owner_player_id == ^id))
    {sessions, _} = Repo.delete_all(from(s in GameSession, where: s.id in ^session_ids))
    {drafts, _} = Repo.delete_all(owned_drafts)

    {rules, _} =
      Repo.delete_all(
        from(r in AdmitRule, where: r.kind == "x_user_id" and r.value == ^x_user_id)
      )

    Repo.delete!(player)

    %{
      sessions: sessions,
      drafts: drafts,
      ai_calls: calls,
      oban_jobs: jobs,
      characters: characters,
      admit_rules: rules
    }
  end

  defp update(id, attrs) do
    case get(id) do
      nil -> {:error, :not_found}
      player -> player |> Player.changeset(attrs) |> Repo.update()
    end
  end

  defp now, do: DateTime.truncate(DateTime.utc_now(), :second)

  @doc false
  @spec player_name(term()) :: String.t()
  def player_name(owner) when is_binary(owner) do
    ReviewerCodes.named_label(owner) || other_name(owner)
  end

  def player_name(_owner), do: "Team"

  defp other_name(owner) do
    if Boot.owner?(owner), do: "Reviewer", else: x_or_team(get(owner), owner)
  end

  defp x_or_team(%{x_username: username}, _owner) when is_binary(username) and username != "",
    do: username

  defp x_or_team(nil, owner), do: owner
  defp x_or_team(_player, _owner), do: "Team"
end
