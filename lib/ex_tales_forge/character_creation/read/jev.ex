defmodule TalesForge.CharacterCreation.Read.Jev do
  @moduledoc """
  The second read of the player's line, for the people, class and origin the
  aliases (`TalesForge.CharacterCreation.Read.Aliases`) did not find: one
  TypeSafe Jev call, a choice per missing kind over the adventure's canon
  entries (index labels `c0`…) and `none`.

  An answer below #{0.7} confidence, or `none`, writes nothing. The player's
  line is kept as the words, so an off-canon word ("ex-smith") stays next to
  the nearest canon entry. The call uses the `:intent` endpoint
  (`TYPESAFE_INTENT_API_KEY`), no retries, and is recorded in `ai_calls`
  (call type `jev`, purpose `creation_read`, tagged with the draft id). With no
  key, a spend cap reached, or an error, it reads nothing and the turn goes on.
  """

  require Logger

  alias TalesForge.AICalls
  alias TalesForge.Game.WorldCanon

  @model "jev-1.13.0"
  @min_confidence 0.7
  @max_words 120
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
    if TalesForge.IntentJev.configured?() and
         AICalls.Draft.check_spend_caps(opts[:draft_id]) == :ok,
       do: call(ask, opts[:draft_id]),
       else: []
  end

  defp call(%{line: line, canon: canon, missing: kinds}, draft_id) do
    entries =
      Map.new(
        kinds,
        &{&1, Enum.reject(Map.fetch!(canon, @kinds[&1]), fn e -> e.id == "none" end)}
      )

    started_at = DateTime.utc_now()
    t0 = System.monotonic_time(:millisecond)

    result =
      Jev.HTTP.post(%{line: line}, questions(entries),
        endpoint: :intent,
        model: @model,
        max_retries: 0,
        receive_timeout: Application.get_env(:ex_tales_forge, :intent_jev_timeout_ms, 1500)
      )

    call = %{
      started_at: started_at,
      latency_ms: System.monotonic_time(:millisecond) - t0,
      draft_id: draft_id
    }

    decode(
      result,
      %{entries: entries, words: String.slice(String.trim(line), 0, @max_words)},
      call
    )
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

  defp decode({:ok, reply}, %{entries: entries, words: words}, call) do
    record(reply, Map.put(call, :status, "ok"))
    Enum.flat_map(entries, &pick(&1, reply, words))
  end

  defp decode({:error, reason}, _read, call) do
    record(%{}, Map.put(call, :status, "error"))

    Logger.warning(
      "creation read jev failed draft=#{call.draft_id || "none"} reason=#{inspect(reason)}"
    )

    []
  end

  defp pick({kind, list}, reply, words) do
    key = @names[kind]
    confidence = get_in(reply, [:confidence, key])
    i = Enum.find_index(@labels, &(&1 == reply[key]))
    entry = i && is_number(confidence) && confidence >= @min_confidence && Enum.at(list, i)
    if entry, do: [{kind, entry.id, words}], else: []
  end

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
      usage: %{input_tokens: input, output_tokens: 0, cost_ticks: cost_micro * 10_000}
    })
  end
end
