defmodule TalesForge.CharacterCreation.Read.Jev do
  @moduledoc """
  The second read of the player's line, for the people, class and origin the
  aliases (`TalesForge.CharacterCreation.Read.Aliases`) did not find: one
  TypeSafe Jev call, a choice per missing kind over the adventure's canon
  entries (index labels `c0`…) and `none`.

  An answer below #{0.7} confidence, or `none`, writes nothing. The phrase
  that named the origin is kept as the words (`words/2`), so an off-canon word
  ("ex-smith") stays next to the nearest canon entry. A Jev error, or a raise
  in the client, reads nothing and the GM call still runs. The call uses the `:intent` endpoint
  (`TYPESAFE_INTENT_API_KEY`), no retries, and is recorded in `ai_calls`
  (call type `jev`, purpose `creation_read`, tagged with the draft id; a failed
  call keeps its error type and status in `meta`,
  `TalesForge.IntentJev.Failure`, which also logs it and, for a rejected key,
  opens the breaker `TalesForge.IntentJev.Breaker`). With no key, an open
  breaker, a spend cap reached, or an error, it reads nothing and the turn goes on.
  """

  alias TalesForge.AICalls
  alias TalesForge.Game.WorldCanon
  alias TalesForge.IntentJev.{Failure, Gate}

  @model "jev-1.13.0"
  @min_confidence 0.7
  @past_phrase ~r/(?<!\p{L})(?:ex-|former\s+|retired\s+|once\s+(?:an?\s+)?|used\s+to\s+be\s+(?:an?\s+)?|past\s+as\s+(?:an?\s+)?|worked\s+as\s+(?:an?\s+)?)\p{L}[\p{L}'’-]*/iu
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

    with :ok <- Gate.check("creation_read draft=#{draft_id || "none"}"),
         :ok <- AICalls.Draft.check_spend_caps(draft_id) do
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

    decode(result, %{entries: entries, line: line}, call)
  end

  # A raise in the client reads nothing, like an error: the GM call still runs.
  defp post(line, entries) do
    Jev.HTTP.post(%{line: line}, questions(entries),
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

  defp decode({:ok, reply}, %{entries: entries, line: line}, call) do
    record(reply, Map.put(call, :status, "ok"))
    Enum.flat_map(entries, &pick(&1, reply, line))
  end

  defp decode({:error, reason}, _read, call) do
    {_type, meta} = Failure.report(reason, "creation_read draft=#{call.draft_id || "none"}")
    record(%{}, Map.merge(call, %{status: "error", meta: meta}))
    []
  end

  defp pick({kind, list}, reply, line) do
    key = @names[kind]
    confidence = get_in(reply, [:confidence, key])
    i = Enum.find_index(@labels, &(&1 == reply[key]))
    entry = i && is_number(confidence) && confidence >= @min_confidence && Enum.at(list, i)
    if entry, do: [{kind, entry.id, words(kind, line)}], else: []
  end

  @doc """
  The player's words for a `kind` Jev read in `line`: for the origin, the
  phrase that names a past ("ex-smith", "used to be a smith"); else `nil`, so
  the part shows its canon label alone. Never the whole line.

      iex> TalesForge.CharacterCreation.Read.Jev.words("origin", "A surly dwarven ex-smith, warhammer warrior")
      "ex-smith"
  """
  @spec words(String.t(), String.t()) :: String.t() | nil
  def words("origin", line) do
    case Regex.run(@past_phrase, line) do
      [phrase] -> phrase
      nil -> nil
    end
  end

  def words(_kind, _line), do: nil

  defp record(reply, call) do
    usage = Map.get(reply, :usage) || %{}
    input = usage[:input_tokens] || 0

    cost_micro =
      case usage[:cost] do
        cost when is_number(cost) -> round(cost * 1_000_000)
        _ -> round(input * 0.042)
      end

    AICalls.record(%{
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
