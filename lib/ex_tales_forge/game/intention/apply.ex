defmodule TalesForge.Game.Intention.Apply do
  @moduledoc """
  The turn applies the rule-made Intentions of its characters
  (`TalesForge.Game.Intention`, `by: :system`); the code that makes them writes
  nothing.

  `apply_all/2`, in the turn transaction (`TalesForge.Game.Records.Persist`):
  how the NPCs warm to a speaker and how long their concerns waited
  (`TalesForge.Characters.intentions/1`), on their character rows. It
  returns the initiative payloads, which the store broadcasts after the
  commit.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Intention

  @doc """
  Applies the NPC Intentions of session `session_id` in order. A
  `:speak_up` only speaks when the `{:wait, _}` before it, for the same NPC,
  found the concern ready. Returns the initiative payloads to broadcast.
  """
  @spec apply_all(Ecto.UUID.t(), [Intention.t()]) :: [map()]
  def apply_all(session_id, intentions) do
    {payloads, _ready} =
      Enum.reduce(intentions, {[], MapSet.new()}, &apply_one(session_id, &1, &2))

    Enum.reverse(payloads)
  end

  defp apply_one(session_id, %Intention{character_id: id, action: {:wait, delta}}, {out, ready}) do
    case Characters.adjust_concern(session_id, id, delta) do
      {:ok, %{initiative_pending: true}} -> {out, MapSet.put(ready, id)}
      _ -> {out, MapSet.delete(ready, id)}
    end
  end

  defp apply_one(session_id, %Intention{character_id: id, action: :speak_up} = i, {out, ready}) do
    with true <- MapSet.member?(ready, id),
         {:ok, payload} <- Characters.speak_up(session_id, id, i.tick) do
      {[payload | out], ready}
    else
      _ -> {out, ready}
    end
  end

  defp apply_one(session_id, %Intention{character_id: id, action: {:warm, delta}}, acc) do
    {:ok, _score} = Characters.bump_relationship(session_id, id, delta)
    acc
  end
end
