defmodule TalesForge.Game.CharacterTalk.Capture do
  @moduledoc """
  Captures the prompt messages and mind step from one `CharacterTalk` turn
  through `TalesForge.Game.Effects` without extra LLM or Jev calls (#1238).
  """

  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Records.Persist

  @doc "Builds turn adapters that send messages and `mind_step` to the calling process."
  @spec adapters(boolean(), function() | nil) :: Effects.t()
  def adapters(dry_run?, caller) do
    me = self()

    gm = fn gm_turn ->
      send(me, {:character_talk_messages, gm_turn.messages})
      dispatch(dry_run?, caller, gm_turn)
    end

    store = fn persist ->
      send(me, {:character_talk_mind_step, Map.get(persist.ctx, :mind_step)})
      Persist.persist(persist)
    end

    %Effects{gm: gm, store: store, stream: fn _id, _chunk -> :ok end}
  end

  @doc "Drains the captured messages and mind step from the mailbox."
  @spec drain() :: {[map()], map() | nil}
  def drain, do: {last(:character_talk_messages, []), last(:character_talk_mind_step, nil)}

  defp dispatch(true, _caller, _gm_turn), do: {:ok, %GMReply{narrative: ""}}
  defp dispatch(false, nil, gm_turn), do: %Effects{}.gm.(gm_turn)

  defp dispatch(false, caller, gm_turn) do
    case caller.(gm_turn.messages) do
      {:ok, text} when is_binary(text) -> {:ok, %GMReply{narrative: text}}
      {:error, reason} -> {:error, reason}
      other -> {:error, {:bad_reply, other}}
    end
  end

  defp last(tag, acc) do
    receive do
      {^tag, value} -> last(tag, value)
    after
      0 -> acc
    end
  end
end
