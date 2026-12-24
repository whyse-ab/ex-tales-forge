defmodule TalesForge.Game.CharacterVoice.MindStep.GutReaction do
  @moduledoc """
  The gut-reaction tag of an addressed turn (#1235, decision 0116): one Jev
  choice that reads what the player's words did to the addressed character.
  The question text and option labels carry game meaning, so they live here
  in game, not in ai (decision 0017).

  The call reuses the public Jev pick with a short receive timeout
  (INTENT_JEV_TIMEOUT_MS, default 1500 ms). It returns one tag of the closed
  set of gut-reaction tags, or nil when Jev gives no valid tag.
  """

  import Ecto.Query

  alias TalesForge.AI.Jev
  alias TalesForge.Game.CharacterVoice.PostureFacts
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Turn.State
  alias TalesForge.Repo

  @default_timeout_ms 1500

  @question "Read what the character says to the person in front of them. " <>
              "What does the character's move do to that person?"

  @options [
    {"evidence", "evidence: shows or names proof of what the person did or hides"},
    {"public_pressure", "public pressure: presses the person in front of other people"},
    {"threat", "threat: threatens, insults or intimidates the person"},
    {"appeal_to_trust", "appeal to trust: offers trust, safety, secrecy or a fair deal"},
    {"polite_inquiry", "polite inquiry: asks a polite question or makes polite talk"},
    {"bluff",
     "bluff: claims to know something without showing proof, or tries to trick the person"},
    {"neutral", "neutral: none of the other moves"}
  ]

  @doc "The structured-facts move of the mind step for the addressed character."
  @spec move(State.t(), map() | nil, String.t()) :: map()
  def move(%State{session: game} = turn, ask, character_id) do
    rows = State.rows(turn)
    me = Session.id(game.id, character_id) || character_id
    player = Cast.player(game.id)

    PostureFacts.of(game.id, rows, {me, player})
    |> Map.put(:command, command(ask))
    |> Map.put(:turn_number, turn.number)
  end

  defp command(%{hook: hook}) when is_binary(hook), do: :ask
  defp command(%{words: words}) when is_binary(words), do: :say
  defp command(_ask), do: nil

  @doc """
  The move with the gut-reaction tag as `:gut`, or the move unchanged when
  Jev is switched off (`INTENT_JEV`), not configured, refused by the gate,
  fails, or gives no valid tag. The turn never fails.
  """
  @spec put_gut(map(), {State.t(), map() | nil, String.t()}) :: map()
  def put_gut(move, {turn, ask, character_id}) do
    with :on <- Application.get_env(:ex_tales_forge, :intent_jev, :off),
         true <- Jev.configured?(),
         :ok <- Jev.check("gut_reaction"),
         tag when is_binary(tag) <- tag(turn, ask, {character_id, move}) do
      Map.put(move, :gut, tag)
    else
      _fallback -> move
    end
  rescue
    _exception -> move
  catch
    _kind, _reason -> move
  end

  @doc """
  The gut-reaction tag for the addressed character, or nil. The move holds
  the structured facts of the mind step (evidence items, witnesses).
  """
  @spec tag(State.t(), map() | nil, {String.t(), map()}) :: String.t() | nil
  def tag(%State{} = turn, ask, {character_id, move}) do
    questions = [gut: %{question: @question, options: @options, none: "No move to read."}]
    opts = [purpose: "gut_reaction", session_id: turn.session.id, receive_timeout: timeout_ms()]

    case Jev.pick(text(turn, ask, {character_id, move}), questions, opts) do
      {:ok, %{gut: gut}} when is_binary(gut) -> gut
      _none_or_failed -> nil
    end
  end

  defp timeout_ms,
    do: Application.get_env(:ex_tales_forge, :intent_jev_timeout_ms, @default_timeout_ms)

  defp text(%State{session: game} = turn, ask, {character_id, move}) do
    items = List.wrap(move[:items]) ++ List.wrap(move[:shown_items])

    [
      "The character says: " <> words(turn, ask),
      last_reply_line(game.id, character_id),
      "Evidence items in the scene: " <> list(items),
      "Other people present: " <> list(move[:witnesses])
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n")
  end

  defp words(_turn, %{words: words}) when is_binary(words), do: words
  defp words(_turn, %{hook: hook}) when is_binary(hook), do: hook
  defp words(turn, _ask), do: turn.raw_action

  defp last_reply_line(game_id, character_id) do
    case last_reply(game_id, character_id) do
      reply when is_binary(reply) and reply != "" -> "The person replied last time: " <> reply
      _none -> nil
    end
  end

  # The reply of the last turn in which the player said something to this character.
  defp last_reply(game_id, character_id) do
    me = Session.id(game_id, character_id) || character_id
    player = Cast.player(game_id)

    Repo.one(
      from e in SessionEvent,
        join: t in Turn,
        on: t.game_session_id == e.game_session_id and t.turn_number == e.turn_number,
        where: e.game_session_id == ^game_id and e.kind == "chronicle.fact",
        where: fragment("?->>'fact'", e.payload) == "said",
        where: fragment("?->>'speaker'", e.payload) == ^player,
        where: fragment("?->>'listener'", e.payload) == ^me,
        order_by: [desc: e.turn_number],
        limit: 1,
        select: t.narrative
    )
  end

  defp list(values) do
    case values |> List.wrap() |> Enum.uniq() do
      [] -> "none"
      ids -> Enum.join(ids, ", ")
    end
  end
end
