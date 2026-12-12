defmodule TalesForge.Game.ProseCheck do
  @moduledoc """
  The prose post-check of the turn pipeline (design §5): it compares the GM
  prose with the outcome record (`TalesForge.Game.OutcomeRecord`). Each
  mismatch counts as 1 bug. The check only logs; there is no GM re-run.

  Six kinds of mismatch, with simple pattern rules:

    * `:coins` — the prose names a coin amount, and the record has no coin
      change of that size. A price named with no verb that moves coins
      ("Five copper for the stew") is a quote, not a mismatch;
    * `:paid` — the prose tells coins handed over or taken with no amount
      ("the coins you slide across", "sweeps up your coins"), and the
      record has no coin change. A price the trader names is not `:paid`,
      so an unclear turn's question may quote one (Gorim session c716026a);
    * `:item` — the prose hands the character an item ("hands you a loaf",
      "slides a token across to you", "ladles stew into a bowl in front of
      you"), and the record has no item gain with that name. A turn that
      paid coins serves the food or drink it paid for, so the placing
      pattern counts only on a turn with no payment. A gift is a trade at
      0c that the server booked: its item is in the record's gains;
    * `:location` — the prose moves the character to a named place
      ("you step out into Market Square"), and the record has no move;
    * `:clock` — the prose skips time ("the next morning", "hours later"),
      and the record clock moved less than 4 hours;
    * `:wound` — only when the record has a combat exchange
      (`TalesForge.Game.Combat`): the prose tells blood
      or a wound on the foe, and the attack missed; or the prose tells a
      strike on the character, and no counterattack hit.

  Pure: no Repo, no LLM.
  """

  alias TalesForge.Game.ProseCheck.Goods
  alias TalesForge.Game.WorldClock

  @type kind :: :coins | :paid | :item | :location | :clock | :wound
  @type mismatch :: %{kind: kind(), detail: String.t()}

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
    "twelve" => 12,
    "fifteen" => 15,
    "twenty" => 20,
    "fifty" => 50,
    "hundred" => 100
  }

  @copper %{"copper" => 1, "coppers" => 1, "silver" => 10, "silvers" => 10, "gold" => 500}

  @number_words @numbers |> Map.keys() |> Enum.sort_by(&(-byte_size(&1))) |> Enum.join("|")

  @coin_re ~r/\b(\d+|#{@number_words})\s+(copper|coppers|silver|silvers|gold)\b/
  # A sentence that names a price and has no verb that moves coins: "Five
  # copper for the stew", "it costs two copper" (#847, session c1b90ed0,
  # turn 3). It is a quote, so `coins/2` leaves it out.
  @quote_re ~r/(?<=^|[.!?])(?![^.!?]*\b(?:slides?|hands?|gives?|pays?|paid|passes?|tosses?|counts?|pockets?|takes?|lays?|presses|drops?|pushes?)\b)[^.!?]*(?:\b(?:\d+|#{@number_words})\s+(?:coppers?|silvers?|gold)\s+(?:for|per|a|an|each|apiece)\b|\b(?:costs?|priced?|asks?|asking|charges?)\b)[^.!?]*/

  # Coins handed over or taken with no amount: "the coins you slide across
  # the counter", "pockets your coins". Gorim session c716026a, turn 3.
  @handover_re ~r/\bcoins?\s+you\s+(?:slide|slid|hand|pass|give|count|lay|set|put|push)\b|\b(?:sweeps|scoops|takes|pockets|collects|accepts|tucks)\s+(?:up\s+)?(?:the|your)\s+(?:coins?|coppers|silvers?|gold)\b/

  @move_re ~r/\b[Yy]ou\s+(?:step|walk|head|go|move|arrive|stride|wander)\s+(?:out\s+|back\s+)?(?:into|to|at|in|onto)\s+(?:the\s+)?([A-Z][A-Za-z']+(?:\s+[A-Z][A-Za-z']+)*)/

  @skip_re ~r/\b(?:next morning|the next day|morning dawns|dawn breaks|hours later|overnight|by morning|you sleep|you wake)\b/i

  @night_ticks 4 * 60

  @foe_wound_re ~r/\b(?:blood|bloody|bleeds?|bleeding|bled|gash(?:es)?|wound(?:s|ed)?|cut along|draws? blood)\b/i

  @player_hit_re ~r/\b(?:hits?|strikes?|drives?|slams?|smashes?|cuts?|stabs?|slashes?|punch(?:es)?|kicks?|clubs?)\b[^.!?;]{0,40}\b(?:you|your)\b/i

  @you_re ~r/\b(?:you|your)\b/i

  @doc """
  The mismatches between `prose` and the outcome `record`.

      iex> record = %{"coins" => %{"delta_copper" => 0}, "items" => %{"gained" => [], "lost" => []},
      ...>   "location" => %{"from" => "valley_inn", "to" => "valley_inn"},
      ...>   "clock" => %{"tick_before" => 72, "tick_after" => 73}}
      iex> TalesForge.Game.ProseCheck.check("Brenna slides you three copper.", record) |> Enum.map(& &1.kind)
      [:coins]
      iex> TalesForge.Game.ProseCheck.check("Brenna nods.", record)
      []
      iex> TalesForge.Game.ProseCheck.check("Brenna eyes the coins you slide across.", record) |> Enum.map(& &1.detail)
      ["coins you slide"]
  """
  @spec check(String.t() | nil, map() | nil) :: [mismatch()]
  def check(prose, record) when is_binary(prose) and is_map(record) do
    coins(prose, record) ++
      paid(prose, record) ++
      Goods.check(prose, record) ++
      location(prose, record) ++ clock(prose, record) ++ wound(prose, record)
  end

  def check(_prose, _record), do: []

  @doc "The session event that stores the mismatches (kind `turn.prose_mismatch`), or nil."
  @spec event([mismatch()], map()) :: map() | nil
  def event([], _record), do: nil

  def event(mismatches, record) do
    %{
      "kind" => "turn.prose_mismatch",
      "actor" => "server",
      "player_aware" => false,
      "tick" => get_in(record, ["clock", "tick_after"]) || 0,
      "location_id" => get_in(record, ["location", "to"]),
      "payload" => %{
        "count" => length(mismatches),
        "mismatches" =>
          Enum.map(mismatches, &%{"kind" => Atom.to_string(&1.kind), "detail" => &1.detail})
      }
    }
  end

  @doc """
  The kinds that count with no flag, for a turn with the `clarify` question
  (`TalesForge.Game.Clarify`, nil on a clear turn) and the outcome `record`.
  `:wound` always counts. An unclear turn moves nothing, so coins handed
  over and items count there too (a price the question quotes does not).
  A turn with no coin change and no item gained (no trade and no gift)
  also counts goods handed over (#847).

      iex> record = %{"coins" => %{"delta_copper" => 0}, "items" => %{"gained" => []}}
      iex> TalesForge.Game.ProseCheck.unflagged(nil, record)
      [:wound, :item]
      iex> TalesForge.Game.ProseCheck.unflagged(nil, put_in(record, ["coins", "delta_copper"], -5))
      [:wound]
      iex> TalesForge.Game.ProseCheck.unflagged(%{}, record)
      [:wound, :paid, :item]
  """
  @spec unflagged(map() | nil, map() | nil) :: [kind()]
  def unflagged(clarify, _record) when is_map(clarify), do: [:wound, :paid, :item]

  def unflagged(_clarify, %{"coins" => %{"delta_copper" => 0}, "items" => %{"gained" => []}}),
    do: [:wound, :item]

  def unflagged(_clarify, _record), do: [:wound]

  defp coins(prose, record) do
    delta = abs(delta_copper(record))
    stated = Regex.replace(@quote_re, String.downcase(prose), "")

    for [text, n, denom] <- Regex.scan(@coin_re, stated),
        amount(n) * @copper[denom] != delta,
        do: %{kind: :coins, detail: text}
  end

  defp paid(prose, record) do
    for [text] <- Regex.scan(@handover_re, String.downcase(prose)),
        delta_copper(record) == 0,
        do: %{kind: :paid, detail: text}
  end

  # The record's coin change for the character, in copper (0 when none).
  defp delta_copper(record), do: get_in(record, ["coins", "delta_copper"]) || 0

  defp amount(n), do: Map.get(@numbers, n) || String.to_integer(n)

  defp location(prose, %{"location" => %{"from" => same, "to" => same}}) do
    for [_, place] <- Regex.scan(@move_re, prose), do: %{kind: :location, detail: place}
  end

  defp location(_prose, _record), do: []

  # A sentence with a wound word and no "you" tells a wound on the foe. A
  # strike verb with "you" or "your" close after it tells a hit on the
  # character. A dead or down foe already in the record is a booked hit.
  defp wound(prose, %{"combat" => %{"attack" => attack} = combat}) do
    foe_wound(prose, attack["hit"]) ++ player_wound(prose, get_in(combat, ["counter", "hit"]))
  end

  defp wound(_prose, _record), do: []

  defp foe_wound(_prose, true), do: []

  defp foe_wound(prose, _missed) do
    prose
    |> String.split(~r/(?<=[.!?])\s+/)
    |> Enum.reject(&Regex.match?(@you_re, &1))
    |> Enum.find_value(&Regex.run(@foe_wound_re, &1))
    |> wound_found("foe: ")
  end

  defp player_wound(_prose, true), do: []

  defp player_wound(prose, _missed),
    do: @player_hit_re |> Regex.run(prose) |> wound_found("character: ")

  defp wound_found(nil, _who), do: []
  defp wound_found([words | _], who), do: [%{kind: :wound, detail: who <> words}]

  defp clock(prose, record) do
    before = get_in(record, ["clock", "tick_before"]) || 0
    after_turn = get_in(record, ["clock", "tick_after"]) || before
    minutes = (after_turn - before) * WorldClock.minutes_per_tick()

    case Regex.run(@skip_re, prose) do
      [words] when minutes < @night_ticks -> [%{kind: :clock, detail: words}]
      _ -> []
    end
  end
end
