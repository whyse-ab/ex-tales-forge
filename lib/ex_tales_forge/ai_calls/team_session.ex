defmodule TalesForge.AICalls.TeamSession do
  @moduledoc """
  The $1 session cap skips GitHub team sessions, including older sessions
  with no owner (every prod tale created before X sign-in). Playtest bot
  sessions still face the session cap. The day pool still applies to
  everyone, team included.
  """

  import Ecto.Query, only: [where: 3]

  alias TalesForge.Repo
  alias TalesForge.Schemas.GameCharacter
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
      %GameSession{owner: owner} -> not bot_session?(session_id) and team_owner?(owner)
      _ -> false
    end
  end

  # Playtest runs create a bot-controlled character and no owner; they still
  # face the session cap. Human tales with no owner are pre-#776 team sessions.
  defp bot_session?(session_id) do
    GameCharacter
    |> where([c], c.game_session_id == ^session_id and c.controller == "bot")
    |> Repo.exists?()
  end

  defp team_owner?(nil), do: true
  defp team_owner?("reviewer:" <> _), do: false

  defp team_owner?(owner) do
    # Player ids are UUIDs. Team owners are GitHub logins (or email).
    match?(:error, Ecto.UUID.cast(owner))
  end
end
