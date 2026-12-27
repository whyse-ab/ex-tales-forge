defmodule TalesForge.Game.Chronicle.Agreement do
  @moduledoc """
  Accepting the terms a character stated (#1276, #1310): Elixir reads the
  player's words and the terms the listener stated, and books one `agreed` fact.
  """

  import Ecto.Query

  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Chronicle.Agreement.Words
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Say
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Turn.State
  alias TalesForge.Repo

  @spec apply(State.t()) :: State.t()
  def apply(%State{} = turn) do
    case accepted(turn) do
      {player, listener, terms} -> turn |> unskilled() |> book({player, listener, terms})
      nil -> turn
    end
  end

  @spec accepted(State.t()) :: {String.t(), String.t(), String.t()} | nil
  def accepted(%State{} = turn) do
    with %{words: words} <- Say.read(turn),
         {player, listener, terms} <- stated(turn),
         true <- Words.accepts?(words, terms) do
      {player, listener, terms}
    else
      _no_acceptance -> nil
    end
  end

  defp stated(%State{session: session, number: number} = turn) do
    player = Cast.player(session.id)
    rows = State.rows(turn)

    with true <- is_binary(player),
         nil <- Offers.open(rows, player),
         %{"listener" => listener} when is_binary(listener) <- last_said(rows, player),
         terms when is_binary(terms) <- stated_terms(session.id, {player, listener}, number) do
      {player, listener, terms}
    else
      _none -> nil
    end
  end

  defp last_said(rows, player),
    do: rows |> Facts.facts("said") |> Enum.filter(&(&1["speaker"] == player)) |> List.last()

  defp stated_terms(session_id, {player, listener}, before) do
    Repo.all(
      from e in SessionEvent,
        join: t in Turn,
        on: t.game_session_id == e.game_session_id and t.turn_number == e.turn_number,
        where: e.game_session_id == ^session_id and e.kind == "chronicle.fact",
        where: fragment("?->>'fact'", e.payload) == "said",
        where: fragment("?->>'speaker'", e.payload) == ^player,
        where: fragment("?->>'listener'", e.payload) == ^listener,
        where: e.turn_number < ^before,
        order_by: [desc: e.turn_number],
        select: t.narrative
    )
    |> Enum.find(&(is_binary(&1) and Words.states_terms?(&1)))
  end

  defp unskilled(%State{intent: %PlayerAction{action: action} = intent} = turn) do
    parameters = Map.delete(action.parameters || %{}, "skill")
    %{turn | intent: %{intent | action: %{action | parameters: parameters}}}
  end

  defp book(%State{} = turn, {player, listener, terms}) do
    fact = %{
      kind: "chronicle.fact",
      tick: Facts.tick(State.rows(turn)),
      actor: player,
      payload: %{"fact" => "agreed", "who" => player, "with" => listener, "terms" => terms}
    }

    %{turn | facts: turn.facts ++ [fact]}
  end

  @spec prompt_line(String.t(), String.t(), String.t()) :: String.t() | nil
  def prompt_line(session_id, me, player) do
    case this_turn(session_id, {player, me}) do
      {words, terms} ->
        if open?(session_id, player) or not Words.accepts?(words, terms),
          do: earlier(session_id, player, me),
          else: closed(terms)

      nil ->
        earlier(session_id, player, me)
    end
  end

  defp open?(session_id, player),
    do: Offers.open(TalesForge.Game.Chronicle.load(session_id), player) != nil

  defp this_turn(session_id, {player, listener}) do
    next =
      Repo.one(
        from t in Turn,
          where: t.game_session_id == ^session_id,
          select: coalesce(max(t.turn_number), 0) + 1
      )

    said =
      Repo.one(
        from e in SessionEvent,
          where: e.game_session_id == ^session_id and e.kind == "chronicle.fact",
          where: fragment("?->>'fact'", e.payload) == "said",
          where: fragment("?->>'speaker'", e.payload) == ^player,
          where: e.turn_number == ^next,
          order_by: [desc: fragment("seq")],
          limit: 1,
          select: {fragment("?->>'listener'", e.payload), fragment("?->>'words'", e.payload)}
      )

    case said do
      {^listener, words} ->
        case stated_terms(session_id, {player, listener}, next) do
          terms when is_binary(terms) -> {words, terms}
          _none -> nil
        end

      _other ->
        nil
    end
  end

  defp earlier(session_id, player, me) do
    terms =
      Repo.one(
        from e in SessionEvent,
          where: e.game_session_id == ^session_id and e.kind == "chronicle.fact",
          where: fragment("?->>'fact'", e.payload) == "agreed",
          where: fragment("?->>'who'", e.payload) == ^player,
          where: fragment("?->>'with'", e.payload) == ^me,
          order_by: [desc: fragment("seq")],
          limit: 1,
          select: fragment("?->>'terms'", e.payload)
      )

    if is_binary(terms), do: line("Earlier, the player", terms)
  end

  defp closed(terms), do: line("The player", terms)

  defp line(who, terms) do
    "## The deal is closed\n#{who} accepted your stated terms or swore to them: \"#{String.trim(terms)}\" " <>
      "The deal is closed. Confirm it in one line and move on to what comes next. " <>
      "Do not state the terms again as if they were still open, and do not ask for the oath again."
  end
end
