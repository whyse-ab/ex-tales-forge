defmodule TalesForge.AICalls.TeamSession do
  @moduledoc """
  The $1 session cap skips GitHub team sessions. The day pool still applies
  to everyone, team included. Playtest runs and older sessions with no
  owner still face the session cap.
  """

  alias TalesForge.Repo
  alias TalesForge.Schemas.GameSession

  @bot_purposes ~w(persona scorer persona_interview)

  @doc "The session cap for this call, or nil when it does not apply."
  @spec session_limit(Ecto.UUID.t() | nil, String.t(), keyword()) :: integer() | nil
  def session_limit(_session_id, purpose, _caps) when purpose in @bot_purposes, do: nil

  def session_limit(session_id, _purpose, caps) do
    case caps[:session_micro_usd] do
      nil -> nil
      limit -> if team?(session_id), do: nil, else: limit
    end
  end

  defp team?(nil), do: false

  defp team?(session_id) do
    case Repo.get(GameSession, session_id) do
      %GameSession{owner: owner} -> team_owner?(owner)
      _ -> false
    end
  end

  defp team_owner?(nil), do: false
  defp team_owner?("reviewer:" <> _), do: false

  defp team_owner?(owner) do
    # Player ids are UUIDs. Team owners are GitHub logins (or email).
    match?(:error, Ecto.UUID.cast(owner))
  end
end
