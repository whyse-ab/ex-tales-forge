defmodule TalesForge.Game.Chronicle.Agreement do
  @moduledoc """
  Accepting the terms a character stated (#1276): Elixir reads the player's
  words and the listener's last reply, and the turn books one `agreed` fact.
  """

  import Ecto.Query

  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Say
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Turn.State
  alias TalesForge.Repo

  @number "\\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty"
  @amount ~r/\b(#{@number})\s+(coppers?|silvers?|gold)\b/u

  @numbers %{
    "a" => 1,
    "an" => 1,
    "one" => 1,
    "two" => 2,
    "three" => 3,
    "four" => 4,
    "five" => 5,
    "six" => 6,
    "seven" => 7,
    "eight" => 8,
    "nine" => 9,
    "ten" => 10,
    "eleven" => 11,
    "twelve" => 12,
    "fifteen" => 15,
    "twenty" => 20
  }

  @accepts [
    ~r/(?<!\bno )(?<!\bnot )\bdeal\b(?!\s+with)/u,
    ~r/(?<!\bnot )\bagreed\b/u,
    ~r/(?<!\bnot )(?<!\bdont )\b(?:i|we)\s+accept\b/u,
    ~r/\b(?:#{@number})\s+(?:coppers?|silvers?|gold)(?:\s+each)?\s+it\s+is\b/u
  ]

  @counter ~r/\b(?:how|what)\s+about\b|\binstead\b|\bcounter/u

  @spec apply(State.t()) :: State.t()
  def apply(%State{} = turn) do
    case accepted(turn) do
      {player, listener, reply} -> turn |> unskilled() |> book({player, listener, reply})
      nil -> turn
    end
  end

  @spec accepted(State.t()) :: {String.t(), String.t(), String.t()} | nil
  def accepted(%State{} = turn) do
    with %{words: words} <- Say.read(turn),
         {player, listener, reply} <- stated(turn),
         true <- accepts?(words, reply) do
      {player, listener, reply}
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
         reply when is_binary(reply) <- last_reply(session.id, {player, listener}, number) do
      {player, listener, reply}
    else
      _none -> nil
    end
  end

  @spec accepts?(String.t(), String.t()) :: boolean()
  def accepts?(words, reply) do
    words = normalize(words)
    reply = normalize(reply)
    stated = amounts(reply)
    named = amounts(words)

    (stated != [] or Regex.match?(~r/\bterms?\b/u, reply)) and
      Enum.any?(@accepts, &Regex.match?(&1, words)) and
      not Regex.match?(@counter, words) and
      Enum.all?(named, &(&1 in stated))
  end

  defp last_said(rows, player),
    do: rows |> Facts.facts("said") |> Enum.filter(&(&1["speaker"] == player)) |> List.last()

  defp last_reply(session_id, {player, listener}, number) do
    Repo.one(
      from e in SessionEvent,
        join: t in Turn,
        on: t.game_session_id == e.game_session_id and t.turn_number == e.turn_number,
        where: e.game_session_id == ^session_id and e.kind == "chronicle.fact",
        where: fragment("?->>'fact'", e.payload) == "said",
        where: fragment("?->>'speaker'", e.payload) == ^player,
        where: fragment("?->>'listener'", e.payload) == ^listener,
        where: e.turn_number < ^number,
        order_by: [desc: e.turn_number],
        limit: 1,
        select: t.narrative
    )
  end

  defp unskilled(%State{intent: %PlayerAction{action: action} = intent} = turn) do
    parameters = Map.delete(action.parameters || %{}, "skill")
    %{turn | intent: %{intent | action: %{action | parameters: parameters}}}
  end

  defp book(%State{} = turn, {player, listener, reply}) do
    fact = %{
      kind: "chronicle.fact",
      tick: Facts.tick(State.rows(turn)),
      actor: player,
      payload: %{"fact" => "agreed", "who" => player, "with" => listener, "terms" => reply}
    }

    %{turn | facts: turn.facts ++ [fact]}
  end

  defp amounts(text) do
    for [_, n, unit] <- Regex.scan(@amount, text), do: {count(n), String.trim_trailing(unit, "s")}
  end

  defp count(n) do
    case Integer.parse(n) do
      {q, ""} -> q
      _word -> @numbers[n]
    end
  end

  defp normalize(text) do
    text
    |> String.downcase()
    |> String.replace(["’", "'"], "")
    |> String.split(~r/[^\p{L}\p{N}]+/u, trim: true)
    |> Enum.join(" ")
  end

  @spec prompt_line(String.t(), String.t(), String.t()) :: String.t() | nil
  def prompt_line(session_id, me, player) do
    case this_turn(session_id, {player, me}) do
      {words, reply} ->
        if open?(session_id, player) or not accepts?(words, reply),
          do: earlier(session_id, player, me),
          else: closed(reply)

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
        case last_reply(session_id, {player, listener}, next) do
          reply when is_binary(reply) -> {words, reply}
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

    if is_binary(terms) do
      "## The deal is closed\nEarlier, the player accepted your stated terms: \"#{String.trim(terms)}\" " <>
        "The deal is closed. Do not reopen the same terms unless the player changes them."
    end
  end

  defp closed(reply) do
    "## The deal is closed\nThe player accepted your stated terms: \"#{String.trim(reply)}\" " <>
      "The deal is closed. Confirm it in one line and move on to what comes next. " <>
      "Do not state the terms again as if they were still open."
  end
end
