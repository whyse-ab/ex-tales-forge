defmodule TalesForge.Game.Chronicle.Say do
  @moduledoc """
  The `/say` of a turn (#964, decision 0046). The turn plays the `/say`
  command, which booked its `said` fact first (facts first, decision 0025).
  The listener gets the words in its NPC context for this one turn, so it
  answers in character. A price question to a seller adds `trade`
  (`TalesForge.Game.Chronicle.Say.Trade`, #989). For words to the room
  that nobody answers, `npc` is nil, and the words fall flat
  (`TalesForge.Game.Context.player_request_section/1`, #1015).
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Say.Trade
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Turn.State

  @typedoc """
  What the player said this turn: the slug of the listener and the words.
  `hook` is always nil: the GM prompt reads a say in the place of an ask
  (`TalesForge.Game.Chronicle.Hooks.View.for_turn/2`).
  """
  @type t :: %{npc: String.t() | nil, hook: nil, words: String.t(), trade: Trade.t() | nil}

  @doc "The `/say` of the turn: the last `said` fact of the player, or nil."
  @spec read(State.t()) :: t() | nil
  def read(%State{session: session, raw_action: raw} = turn) when is_binary(raw) do
    with true <- speech?(turn),
         player when is_binary(player) <- Cast.player(session.id),
         rows = Chronicle.load(session.id),
         %{"listener" => listener, "words" => words} = said <- last(rows, player) do
      %{
        npc: Session.slug(session.id, listener),
        hook: nil,
        words: words,
        trade: Trade.of(rows, said)
      }
    else
      _no_say -> nil
    end
  end

  def read(_turn), do: nil

  @spec speech?(State.t()) :: boolean()
  def speech?(%State{raw_action: raw, opts: opts}) when is_binary(raw),
    do: opts[:said] == true or say?(raw)

  def speech?(_turn), do: false

  defp last(rows, speaker),
    do: rows |> Facts.facts("said") |> Enum.filter(&(&1["speaker"] == speaker)) |> List.last()

  # The turn of a `/say`, or of the shortcut `'<words>`.
  defp say?("'" <> _words), do: true

  defp say?(raw), do: match?({:ok, _args}, Commands.Say.parse(String.split(raw)))
end
