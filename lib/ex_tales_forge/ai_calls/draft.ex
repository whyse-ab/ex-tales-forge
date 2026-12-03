defmodule TalesForge.AICalls.Draft do
  @moduledoc """
  The creation GM's calls (purpose `creation_gm`) have no game session: their
  `ai_calls` rows carry the id of the player's stored character draft
  (`character_drafts.id`, column `draft_id`), and this module caps the spend
  per draft. `TalesForge.AICalls.check_spend_caps/3` takes a session id only,
  so a draft id needs its own check; a session id is never faked for it.

  The draft cap uses the session limit (`AI_CAP_SESSION_USD`, config
  `:ai_spend_caps` `:session_micro_usd`), so a draft may spend what a session
  may. Both are off when the limit is unset. The day cap
  (`AI_CAP_DAY_USD`) applies to every call, as for any other.

  The draft row is deleted when the tale begins; its rows keep their tag
  (there is no foreign key), so the cost stays attributable.
  """

  import Ecto.Query

  alias TalesForge.AICalls
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @doc "Micro-USD spent by the creation GM on one draft (the rows tagged with `draft_id`)."
  @spec total_cost(Ecto.UUID.t()) :: non_neg_integer()
  def total_cost(draft_id) do
    AICall
    |> where([c], c.draft_id == ^draft_id)
    |> select([c], type(coalesce(sum(c.cost_micro_usd), 0), :integer))
    |> Repo.one()
  end

  @doc """
  `:ok`, or `{:error, {:draft | :day, limit, spent}}` (micro-USD) when the
  draft's spend has reached the session limit, or the day's spend the day
  limit. A call without a draft id only faces the day cap.
  """
  @spec check_spend_caps(Ecto.UUID.t() | nil, DateTime.t()) ::
          :ok | {:error, {:draft | :day, integer(), integer()}}
  def check_spend_caps(draft_id, now \\ DateTime.utc_now()) do
    caps = Application.get_env(:ex_tales_forge, :ai_spend_caps, [])

    with :ok <- check(:draft, caps[:session_micro_usd], draft_id && total_cost(draft_id)) do
      check(:day, caps[:day_micro_usd], AICalls.total_cost_since(AICalls.day_start(now)))
    end
  end

  defp check(kind, limit, spent) when is_integer(limit) and is_integer(spent) and spent >= limit,
    do: {:error, {kind, limit, spent}}

  defp check(_kind, _limit, _spent), do: :ok
end
