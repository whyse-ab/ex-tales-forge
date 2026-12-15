defmodule TalesForge.Game.Records.Events do
  @moduledoc """
  Writes session events in a Multi. The persist step of a turn
  (`TalesForge.Game.Records.Persist`) and a booked `move`
  (`TalesForge.Game.Chronicle.Move`) write their events with it.
  """

  alias TalesForge.Game.Schemas.SessionEvent

  @doc """
  Adds an insert of each event in `events` to `multi`, with the keys of
  `ids` (`"game_session_id"`, and `"turn_number"` for a turn).
  """
  @spec multi_insert(Ecto.Multi.t(), map(), [map()]) :: Ecto.Multi.t()
  def multi_insert(multi, ids, events) do
    Enum.reduce(events, multi, fn ev, acc ->
      changeset = SessionEvent.changeset(%SessionEvent{}, Map.merge(ev, ids))
      Ecto.Multi.insert(acc, {:event, make_ref()}, changeset)
    end)
  end
end
