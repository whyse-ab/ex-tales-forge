defmodule TalesForge.Characters.Creation.Turn do
  @moduledoc """
  One turn of the creation talk on a draft, with its parts
  (`TalesForge.Characters.Creation.Parts`):

  1. `said/2` stores the player's line and writes what the line itself sets
     (`TalesForge.Characters.Creation.Read.aliases/2`) as the player's parts at
     once, so the page changes before the GM speaks.
  2. `answer/2` (in the GM's background task) asks Jev for the people, class
     and origin still missing, then asks the GM with the parts in the table
     note, then writes the GM's reply as GM parts. A GM part never replaces
     one the player set.
  """

  alias TalesForge.Characters.Creation.{Conversation, Declined, Draft, Parts, Read}
  alias TalesForge.Game.WorldCanon

  @doc "The draft with the player's `line` stored and its parts written, or the reason it was not."
  @spec said(Draft.t(), String.t()) :: {:ok, Draft.t()} | {:error, :empty}
  def said(draft, line) do
    talk = draft.conversation || Conversation.new(draft.adventure_id)

    with {:ok, talk} <- Conversation.player_says(talk, line) do
      canon = WorldCanon.load(draft.adventure_id)
      writes = Read.aliases(last_line(talk), canon)
      {:ok, write(%{draft | conversation: talk}, writes, :player)}
    end
  end

  @doc "The draft after the GM's answer to the last line. Options as `Conversation.reply/2`."
  @spec answer(Draft.t(), keyword()) :: Draft.t()
  def answer(draft, opts) do
    canon = WorldCanon.load(draft.adventure_id)
    talk = draft.conversation
    ask = %{line: last_line(talk), canon: canon, missing: Parts.missing_core(draft.parts)}
    draft = write(draft, Read.jev(ask, opts), :player)

    {answered, proposal} =
      Conversation.reply(talk, opts ++ [parts: draft.parts, declined: draft.declined])

    write(
      %{draft | conversation: answered},
      if(proposal, do: Parts.writes(proposal), else: []),
      :gm
    )
  end

  defp write(draft, writes, by),
    do: Declined.put_all(draft, writes, {by, draft.conversation.player_turns})

  defp last_line(talk) do
    Enum.find_value(Enum.reverse(talk.turns), "", fn
      {:player, text} -> text
      _gm -> nil
    end)
  end
end
