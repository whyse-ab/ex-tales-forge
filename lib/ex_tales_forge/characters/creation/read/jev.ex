defmodule TalesForge.Characters.Creation.Read.Jev do
  @moduledoc """
  The second read of the player's line, for the people, class and origin the
  aliases (`TalesForge.Characters.Creation.Read.Aliases`) did not find: one
  TypeSafe Jev call, a choice per missing kind over the adventure's canon
  entries (index labels `c0`…) and `none`.

  An answer below #{0.7} confidence, or `none`, or one the line does not
  name, writes nothing: a people, class or origin write is kept only when
  the line names that entry (`Read.Aliases`; a past phrase counts only when it
  names the origin, `Read.PastCue`). The phrase ("ex-miner") is kept as the
  words; a past phrase that names no origin keeps nothing. A Jev error, or a raise
  in the client, reads nothing and the GM call still runs. The call uses the `:intent` endpoint
  (`TYPESAFE_INTENT_API_KEY`), no retries, and is recorded in `ai_calls`
  (call type `jev`, purpose `creation_read`, tagged with the draft id; a failed
  call keeps its error type and status in `meta`,
  `TalesForge.AI.Jev.report/2`, which also logs it and, for a rejected key,
  opens the breaker). With no key, an open
  breaker, a spend cap reached, or an error, it reads nothing and the turn goes on.
  """

  alias TalesForge.AI.Calls
  alias TalesForge.Characters.Creation.Read.Jev.Writes
  alias TalesForge.Game.WorldCanon

  @model "jev-1.13.0"
  @labels for i <- 0..31, do: :"c#{i}"
  @kinds %{"people" => :peoples, "class" => :classes, "origin" => :origins}
  @names %{"people" => :people, "class" => :class, "origin" => :origin}
  @asks %{
    "people" => "Which people does the player's line say their character is?",
    "class" => "Which class (calling) does the player's line say their character has?",
    "origin" => "Which past (what they did before) does the player's line give their character?"
  }

  @typedoc "What to read: the player's `line`, the `canon` and the `missing` kinds."
  @type ask :: %{line: String.t(), canon: WorldCanon.t(), missing: [String.t()]}

  @doc "The writes for the missing kinds that Jev reads in the line (`[]` when it cannot read)."
  @spec read(ask(), keyword()) :: [{String.t(), String.t(), String.t()}]
  def read(%{missing: []}, _opts), do: []

  def read(%{canon: %WorldCanon{}} = ask, opts) do
    draft_id = opts[:draft_id]

    with :ok <- TalesForge.AI.Jev.check("creation_read draft=#{draft_id || "none"}"),
         :ok <- Calls.Draft.check_spend_caps(draft_id) do
      call(ask, draft_id)
    else
      _ -> []
    end
  end

  defp call(%{line: line, canon: canon, missing: kinds}, draft_id) do
    entries =
      Map.new(
        kinds,
        &{&1, Enum.reject(Map.fetch!(canon, @kinds[&1]), fn e -> e.id == "none" end)}
      )

    started_at = DateTime.utc_now()
    t0 = System.monotonic_time(:millisecond)

    result = post(line, entries)

    call = %{
      started_at: started_at,
      latency_ms: System.monotonic_time(:millisecond) - t0,
      draft_id: draft_id
    }

    decode(result, %{entries: entries, line: line, canon: canon}, call)
  end

  # A raise in the client reads nothing, like an error: the GM call still runs.
  defp post(line, entries) do
    TalesForge.AI.Jev.post(%{line: line}, questions(entries),
      endpoint: :intent,
      model: @model,
      max_retries: 0,
      receive_timeout: Application.get_env(:ex_tales_forge, :intent_jev_timeout_ms, 1500)
    )
  rescue
    exception -> {:error, exception}
  end

  @doc false
  def questions(entries) do
    for {kind, list} <- entries do
      labels =
        list
        |> Enum.zip(@labels)
        |> Map.new(fn {e, label} -> {label, "#{e.label}. #{e.blurb}"} end)
        |> Map.put(:none, "The line does not say")

      {@names[kind], {@asks[kind] <> " Answer none if it does not say.", labels}}
    end
  end

  defp decode({:ok, reply}, %{entries: entries, line: line, canon: canon}, call) do
    record(reply, Map.put(call, :status, "ok"))
    Writes.from_reply(reply, %{entries: entries, line: line, canon: canon})
  end

  defp decode({:error, reason}, _read, call) do
    {_type, meta} =
      TalesForge.AI.Jev.report(reason, "creation_read draft=#{call.draft_id || "none"}")

    record(%{}, Map.merge(call, %{status: "error", meta: meta}))
    []
  end

  defp record(reply, call) do
    usage = Map.get(reply, :usage) || %{}
    input = usage[:input_tokens] || 0

    cost_micro =
      case usage[:cost] do
        cost when is_number(cost) -> round(cost * 1_000_000)
        _ -> round(input * 0.042)
      end

    Calls.record(%{
      purpose: "creation_read",
      call_type: "jev",
      model: Map.get(reply, :model) || @model,
      status: call.status,
      latency_ms: call.latency_ms,
      started_at: call.started_at,
      draft_id: call.draft_id,
      meta: call[:meta],
      usage: %{input_tokens: input, output_tokens: 0, cost_ticks: cost_micro * 10_000}
    })
  end
end

defmodule TalesForge.Characters.Creation.Read.Jev.Writes do
  @moduledoc """
  The people, class and origin writes Jev may keep from a reply
  (`TalesForge.Characters.Creation.Read.Jev`).

  A confident choice is kept only when the player's line names that entry
  (`TalesForge.Characters.Creation.Read.Aliases`), a past phrase for an origin
  included ("ex-miner" names miner; `TalesForge.Characters.Creation.Read.PastCue`).
  An inference the line does not name is dropped, so "your words" means the
  player said it; the part stays blank for the pickers. A past phrase that names
  no origin ("on the run from the Grey Consortium") keeps nothing.
  """

  alias TalesForge.Characters.Creation.Read.Aliases
  alias TalesForge.Characters.Creation.Read.PastCue
  alias TalesForge.Game.WorldCanon

  @min_confidence 0.7
  @labels for i <- 0..31, do: :"c#{i}"
  @names %{"people" => :people, "class" => :class, "origin" => :origin}

  @doc "The kept writes for each asked kind in `reply`."
  @spec from_reply(map(), %{
          entries: %{String.t() => [WorldCanon.Entry.t()]},
          line: String.t(),
          canon: WorldCanon.t()
        }) :: [{String.t(), String.t(), String.t()}]
  def from_reply(reply, %{entries: entries, line: line, canon: canon}) do
    Enum.flat_map(entries, fn {kind, list} ->
      pick(%{kind: kind, list: list, reply: reply, line: line, canon: canon})
    end)
  end

  defp pick(%{kind: kind, list: list, reply: reply, line: line, canon: canon}) do
    key = @names[kind]
    confidence = get_in(reply, [:confidence, key])
    i = Enum.find_index(@labels, &(&1 == reply[key]))
    entry = i && is_number(confidence) && confidence >= @min_confidence && Enum.at(list, i)

    case entry && named(%{kind: kind, id: entry.id, line: line, canon: canon}) do
      {_k, _id, words} -> [{kind, entry.id, words(kind, words)}]
      _none -> []
    end
  end

  # The player's words kept beside the canon entry: for the origin, the past
  # phrase that names it ("ex-miner"); else nil, so the part shows its canon
  # label alone. Never the whole line.
  defp words("origin", words), do: if(PastCue.starts?(words), do: words)
  defp words(_kind, _words), do: nil

  # The alias read of the line for this entry (a past phrase names an origin
  # through the same terms).
  defp named(%{kind: kind, id: id, line: line, canon: canon}) do
    Enum.find(Aliases.read(line, canon), fn {k, found, _words} -> k == kind and found == id end)
  end
end
