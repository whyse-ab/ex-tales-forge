defmodule TalesForge.CharacterCreation.Turn do
  @moduledoc """
  One turn of the creation talk on a draft, with its parts
  (`TalesForge.CharacterCreation.Parts`):

  1. `said/2` stores the player's line and writes what the line itself sets
     (`TalesForge.CharacterCreation.Read.aliases/2`) as the player's parts at
     once, so the slip changes before the GM speaks.
  2. `answer/2` (in the GM's background task) asks Jev for the people, class
     and origin still missing, then asks the GM with the parts in the table
     note, then writes the GM's reply as GM parts. A GM part never replaces
     one the player set.

  The slip's name and origin follow the parts (`Slip.Fold.update/3`).
  """

  alias TalesForge.CharacterCreation.{Conversation, Parts, Read}
  alias TalesForge.CharacterCreation.Slip.Fold
  alias TalesForge.Game.WorldCanon

  @doc "The draft with the player's `line` stored and its parts written, or the reason it was not."
  @spec said(map(), String.t()) :: {:ok, map()} | {:error, :empty | :closed}
  def said(draft, line) do
    talk = draft.conversation || Conversation.new(draft.adventure_id)

    with {:ok, talk} <- Conversation.player_says(talk, line) do
      canon = WorldCanon.load(draft.adventure_id)
      writes = Read.aliases(last_line(talk), canon)
      {:ok, %{draft | conversation: talk} |> write(writes, :player) |> slip(canon)}
    end
  end

  @doc "The draft after the GM's answer to the last line. Options as `Conversation.reply/2`."
  @spec answer(map(), keyword()) :: map()
  def answer(draft, opts) do
    canon = WorldCanon.load(draft.adventure_id)
    talk = draft.conversation
    ask = %{line: last_line(talk), canon: canon, missing: Parts.missing_core(draft.parts)}
    draft = write(draft, Read.jev(ask, opts), :player)
    {answered, proposal} = Conversation.reply(talk, Keyword.put(opts, :parts, draft.parts))

    %{draft | conversation: answered}
    |> write(if(proposal, do: Parts.writes(proposal), else: []), :gm)
    |> slip(canon)
  end

  @doc "True for a talk that closed before it could begin: no line left and the parts not ready."
  @spec dead?(map()) :: boolean()
  def dead?(%{conversation: %Conversation{} = talk, parts: parts}),
    do: Conversation.closed?(talk) and not Parts.ready?(parts)

  def dead?(_draft), do: false

  defp write(draft, writes, by),
    do: %{
      draft
      | parts: Parts.put_all(draft.parts, writes, {by, draft.conversation.player_turns})
    }

  # The slip shows the parts' name and origin (and keeps its line and cues).
  defp slip(%{parts: parts, conversation: talk} = draft, canon) do
    shown = %{
      name: Parts.value(parts, "name"),
      origin_id: Parts.value(parts, "origin"),
      line: nil,
      appearance: nil,
      personality: nil
    }

    %{draft | conversation: %{talk | slip: Fold.update(talk.slip, shown, canon)}}
  end

  defp last_line(talk) do
    Enum.find_value(Enum.reverse(talk.turns), "", fn
      {:player, text} -> text
      _gm -> nil
    end)
  end
end
