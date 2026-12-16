defmodule TalesForge.Game.Chronicle.Say do
  @moduledoc """
  The `/say` of a turn (#964, decision 0046). The turn plays the `/say`
  command, which booked its `said` fact first (facts first, decision 0025).
  The listener gets the words in its NPC context for this one turn, so it
  answers in character.

  A `/say` to a person who sells goods can be a price question (#989,
  decision 0053, `Commands.PriceQuestion`). Then `trade` holds what the GM
  narrates: the offer that the engine opened, or the wares and prices of the
  seller. Else `trade` is nil.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Commands.PriceQuestion
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Turn.State

  @typedoc """
  What the player said this turn: the slug of the listener and the words.
  `hook` is always nil: the GM prompt reads a say in the place of an ask
  (`TalesForge.Game.Chronicle.Hooks.View.for_turn/2`). `trade` is the reply
  of a seller to a price question, or nil.
  """
  @type t :: %{npc: String.t() | nil, hook: nil, words: String.t(), trade: trade() | nil}

  @typedoc """
  The reply of the seller `seller` (its name) to a price question: the open
  `offer` (item name and copper), or no offer and the `wares` with prices.
  """
  @type trade :: %{
          seller: String.t(),
          offer: %{item: String.t(), copper: integer()} | nil,
          wares: [%{item: String.t(), copper: integer()}]
        }

  @doc "The `/say` of the turn: the last `said` fact of the player, or nil."
  @spec read(State.t()) :: t() | nil
  def read(%State{session: session, raw_action: raw}) when is_binary(raw) do
    with {:ok, {Commands.Say, _args}} <- Commands.parse(String.trim(raw)),
         player when is_binary(player) <- Cast.player(session.id),
         rows = Chronicle.load(session.id),
         %{"listener" => listener, "words" => words} <- last(rows, player) do
      %{
        npc: Session.slug(session.id, listener),
        hook: nil,
        words: words,
        trade: trade(rows, {player, listener}, words)
      }
    else
      _no_say -> nil
    end
  end

  def read(_turn), do: nil

  @doc """
  The reply of `listener` to the `words` of `player` on `rows`, as the GM
  narrates it (`t:trade/0`), or nil when the words are no price question.
  """
  @spec trade([Chronicle.row()], {String.t(), String.t()}, String.t()) :: trade() | nil
  def trade(rows, {player, listener}, words) do
    case PriceQuestion.reply(rows, listener, words) do
      {:offer, _item} ->
        offered(rows, player, listener)

      :wares ->
        %{seller: Facts.name(rows, listener), offer: nil, wares: Facts.wares(rows, listener)}

      nil ->
        nil
    end
  end

  defp offered(rows, player, listener) do
    case Offers.open(rows, player) do
      %{seller: ^listener, item: item, copper: copper} ->
        %{
          seller: Facts.name(rows, listener),
          offer: %{item: Facts.name(rows, item), copper: copper},
          wares: []
        }

      _no_offer ->
        nil
    end
  end

  defp last(rows, speaker),
    do: rows |> Facts.facts("said") |> Enum.filter(&(&1["speaker"] == speaker)) |> List.last()
end
