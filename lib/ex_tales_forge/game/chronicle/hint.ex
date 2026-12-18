defmodule TalesForge.Game.Chronicle.Hint do
  @moduledoc """
  Punctuation-only input on the play page (#1056). Input with no letter and
  no digit, such as `?`, `??` or `...`, starts no turn and calls no model.
  The story gets the player's text and a short hint instead. A picked
  clarification option is unchanged.
  """

  alias TalesForge.Game.Chronicle.Story
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo

  @hint "Say what you do, or type / for commands."

  @doc """
  `:play` when the text goes on to the game. For punctuation-only text, the
  stored hint as a chronicle reply, which the play page shows in the story.
  """
  @spec check(Ecto.UUID.t(), String.t(), term()) :: :play | {:ok, map()}
  def check(_session_id, _text, option_id) when not is_nil(option_id), do: :play

  def check(session_id, text, _option_id) do
    if Regex.match?(~r/[\p{L}\p{N}]/u, text), do: :play, else: store(session_id, text)
  end

  defp store(session_id, text) do
    %SessionEvent{player_aware: false}
    |> SessionEvent.changeset(%{
      game_session_id: session_id,
      kind: Story.kind(),
      tick: 0,
      payload: %{"player_text" => text, "engine_line" => @hint, "prose" => nil}
    })
    |> Repo.insert!()

    {:ok, %{status: :chronicle, said: %{command: nil, outcome: :hint, facts: [], prose: nil}}}
  end
end
