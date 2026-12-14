defmodule TalesForge.AI.Jev.Read do
  @moduledoc """
  One player message read by Jev in `TalesForge.AI.Jev.Intent`: what was read
  (`context`, `raw_action`, the decision `opts`) and Jev's answer
  (`reading`, `candidates`, `latency_ms`).
  """

  @enforce_keys [:context, :raw_action]
  defstruct [:context, :raw_action, :reading, opts: [], candidates: [], latency_ms: 0]

  @type t :: %__MODULE__{
          context: map(),
          raw_action: String.t(),
          opts: keyword(),
          reading: TalesForge.AI.Jev.Reading.reading() | nil,
          candidates: [TalesForge.AI.Jev.Reading.candidate()],
          latency_ms: non_neg_integer()
        }
end

defmodule TalesForge.AI.Jev.Path do
  @moduledoc """
  The `path` and `reason` every play turn's `turn.intent` row carries in its
  `meta`: `path` is how the turn was read, `reason` why. It does not depend on
  any per-session setting.

    * `jev` (`ok`): Jev answered.
    * `alias`: the Elixir reader, no Jev call, because of `reason`: `option`
      (the player clicked an option, no read needed) or `switch_off`
      (`INTENT_JEV=off`).
    * `fallback`: Jev was meant to read the turn and the Elixir heuristic did,
      because of `reason`, a `TalesForge.AI.Jev.Failure` type (`auth`,
      `no_key`, `circuit_open`, `timeout`, `server_error`, `http_error`,
      `crashed`, `error`).

  The costs page counts them (`TalesForge.AI.Calls.JevHealth`).
  """

  @doc ~S"""
  The meta for a `path` and `reason`.

      iex> TalesForge.AI.Jev.Path.meta(:fallback, :timeout)
      %{"path" => "fallback", "reason" => "timeout"}
  """
  @spec meta(:jev | :alias | :fallback, atom() | String.t()) :: %{String.t() => String.t()}
  def meta(path, reason), do: %{"path" => to_string(path), "reason" => to_string(reason)}
end

defmodule TalesForge.AI.Jev.Exchanges do
  @moduledoc """
  The exchanges of a live session for `TalesForge.AI.Jev.Window`: its last
  turns (the player's line and the GM narration) and its latest scene (an
  opening or arrival, with no player line), oldest first.
  """

  import Ecto.Query

  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo
  alias TalesForge.World.Schemas.Scene

  @doc "The last `n` exchanges of the session, oldest first; none for n = 0 or no session."
  @spec load(String.t() | nil, non_neg_integer()) :: [TalesForge.AI.Jev.Window.exchange()]
  def load(nil, _n), do: []
  def load(_session_id, 0), do: []

  def load(session_id, n) do
    turns =
      Repo.all(
        from t in Turn,
          where: t.game_session_id == ^session_id,
          order_by: [desc: t.turn_number],
          limit: ^n,
          select: {t.inserted_at, %{"player" => t.player_action, "reply" => t.narrative}}
      )

    scenes =
      Repo.all(
        from s in Scene,
          where: s.game_session_id == ^session_id,
          order_by: [desc: s.inserted_at],
          limit: 1,
          select: {s.inserted_at, %{"player" => nil, "reply" => s.narrative}}
      )

    # Times have a one-second grain: the sort is stable, so a scene comes
    # before the turns of its second, and turns keep their order.
    (scenes ++ Enum.reverse(turns))
    |> Enum.sort_by(&elem(&1, 0), DateTime)
    |> Enum.map(&elem(&1, 1))
    |> Enum.take(-n)
  end
end

defmodule TalesForge.AI.Jev.Intent do
  @moduledoc """
  The player-intent read as one TypeSafe Jev call, wired into live turns behind
  `INTENT_JEV` (`docs/design-jev-intent.md`).

  `INTENT_JEV` is one global switch, read on every turn (`TalesForge.Ops.Config.intent_jev_mode/0`):

    * `off` — the Elixir heuristic reads every turn, no Jev call (path `alias`,
      reason `switch_off`).
    * `on` (the default) — the Jev read drives the turn (`resolve/4`): act at a
      calibrated confidence ≥ `INTENT_ACT_MIN_CONFIDENCE`; clarify when unsure or when
      two plausible readings would play out differently (moving goods or
      coins needs `INTENT_ACT_MIN_CONFIDENCE`, talk only
      `INTENT_ASK_BELOW_CONFIDENCE`), best guess in between
      (`TalesForge.Game.Intent.Clarification`). A clarify moves nothing: the
      GM voices the question in character, echoing the player's words
      (`TalesForge.Game.Intent.Clarify`). The safety label sets
      the GM's quote (`TalesForge.Game.Intent.PlayerQuote`); `nefarious` is declined
      by the GM in character. On a Jev error, a timeout
      (`INTENT_JEV_TIMEOUT_MS`) or no key, the heuristic reads the turn and the
      GM gets the typed summary (path `fallback`).

  The call uses the named Jev endpoint `:intent` (`TYPESAFE_INTENT_API_KEY`,
  `config/runtime.exs`), no retries, and is recorded in `ai_calls` (call type
  `jev`, purpose `intent`). The `turn.intent` step row's `meta` holds the
  decision, its `path` and its `reason` (`TalesForge.AI.Jev.Path`).
  """

  require Logger

  alias TalesForge.AI.Calls
  alias TalesForge.Ops.Config

  alias TalesForge.Game.Intent
  alias TalesForge.Game.Intent.Bands
  alias TalesForge.Game.Intent.Clarification
  alias TalesForge.Game.Intent.Clarify
  alias TalesForge.Game.Rules.Combat

  alias TalesForge.AI.Jev.{Exchanges, Failure, Gate, Path, Read}
  alias TalesForge.AI.Jev.Reading
  alias TalesForge.AI.Jev.SelfCheck
  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Game.Intent.PlayerQuote
  alias TalesForge.Game.Rules.Rest
  alias TalesForge.Game.Structs.PlayerAction
  alias TalesForge.Game.Structs.SingleAction
  alias TalesForge.World

  @model "jev-1.13.0"
  # Headroom over the receive timeout for the hard deadline in post_within/3.
  @deadline_slack_ms 100
  @typedoc """
  The outcome of `resolve/4` in `:on` mode: play `action` (with the GM's
  `gm_quote` and an optional `gm_note`); `:clarify`, a turn that moves
  nothing and whose action carries the question for the GM to voice
  (`PlayerAction.clarify`); or ask with a `clarification` the player picks
  from (an attack with no clear target). `meta` goes on the turn's
  `turn.intent` row either way.
  """
  @type outcome ::
          {:act | :clarify, PlayerAction.t(), %{gm_quote: String.t(), gm_note: String.t() | nil},
           map()}
          | {:ask, map(), map()}

  @doc "True when the `:intent` Jev endpoint has a key (`TYPESAFE_INTENT_API_KEY`)."
  @spec configured?() :: boolean()
  defdelegate configured?, to: Gate

  # --- the call ----------------------------------------------------------------

  @doc """
  One Jev intent read of `text` over the live intent `context`, recorded in
  `ai_calls` (purpose `opts[:purpose]`, default `"intent"`). Adds the last GM
  narration to the context when it has none. Returns `{:ok, reading,
  candidates, latency_ms}` or `{:error, type}` (a `TalesForge.AI.Jev.Failure`
  type: `:no_key` and `:circuit_open` make no call); never raises.
  """
  @spec read(map(), String.t(), keyword()) ::
          {:ok, Reading.reading(), [Reading.candidate()], non_neg_integer()}
          | {:error, atom()}
  def read(context, text, opts \\ []) do
    with :ok <- Gate.check("intent session=#{context["session_id"]}"),
         do: do_read(context, text, opts)
  end

  defp do_read(context, text, opts) do
    purpose = Keyword.get(opts, :purpose, "intent")

    context = with_exchanges(context)
    candidates = Reading.candidates(context)
    started_at = DateTime.utc_now()
    started = System.monotonic_time(:millisecond)

    timeout = Keyword.get(opts, :timeout_ms) || Config.intent_jev_timeout_ms()
    state = Reading.state(context, text)

    result = post_within(state, questions(candidates, context), timeout)

    elapsed = System.monotonic_time(:millisecond) - started
    meta = %{purpose: purpose, latency_ms: elapsed, started_at: started_at}

    case result do
      {:ok, reply} ->
        reading = Reading.decode(reply, candidates, text: text, context: context)
        record_call(context, reply, Map.put(meta, :status, "ok"))
        {:ok, reading, candidates, elapsed}

      {:error, error} ->
        failed(context, error, meta)
    end
  rescue
    e ->
      Failure.report(
        :crashed,
        "intent session=#{context["session_id"]} exception=#{inspect(e.__struct__)}"
      )

      {:error, :crashed}
  end

  # The questions of the read, with the open offer's while one is open.
  defp questions(candidates, context) do
    questions = Reading.questions(candidates, Reading.catalogue(), Config.skill_split?())

    SelfCheck.ask(questions) ++
      Reading.offer_questions(context["open_offer"])
  end

  # A failed call: the ai_calls row (type and reason in its meta) and the log
  # line, both from `Failure.report/2`.
  defp failed(context, error, meta) do
    {type, error_meta} =
      Failure.report(
        error,
        "intent session=#{context["session_id"]} purpose=#{meta.purpose} duration_ms=#{meta.latency_ms}"
      )

    record_call(context, %{}, Map.merge(meta, %{status: "error", meta: error_meta}))
    {:error, type}
  end

  # The receive timeout alone does not bound connecting or a stalled pool, so
  # the whole call also runs under a hard deadline on the player's clock.
  defp post_within(state, questions, timeout) do
    task =
      Task.Supervisor.async_nolink(TalesForge.AI.Jev.Supervisor, fn ->
        Jev.HTTP.post(state, questions,
          endpoint: :intent,
          model: @model,
          max_retries: 0,
          receive_timeout: timeout
        )
      end)

    case Task.yield(task, timeout + @deadline_slack_ms) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      {:exit, _reason} -> {:error, :crashed}
      nil -> {:error, %{reason: :timeout}}
    end
  end

  defp with_exchanges(context) do
    Map.put_new_lazy(context, "exchanges", fn ->
      Exchanges.load(context["session_id"], Config.jev_window_exchanges())
    end)
  end

  # `call`: the row's purpose, status, latency_ms and started_at.
  defp record_call(context, reply, call) do
    usage = Map.get(reply, :usage) || %{}
    input = usage[:input_tokens] || 0

    # Jev bills input tokens only (~$0.042 per 1M input tokens).
    cost_micro =
      case usage[:cost] do
        c when is_number(c) -> round(c * 1_000_000)
        _ -> round(input * 0.042)
      end

    Calls.record(%{
      purpose: call.purpose,
      call_type: "jev",
      model: Map.get(reply, :model) || @model,
      status: call.status,
      latency_ms: call.latency_ms,
      started_at: call.started_at,
      game_session_id: context["session_id"],
      turn_number: context["turn_number"],
      meta: call[:meta],
      usage: %{input_tokens: input, output_tokens: 0, cost_ticks: cost_micro * 10_000}
    })
  end

  # --- on ------------------------------------------------------------------------

  @doc """
  `:on` mode: reads `raw_action` with Jev and decides the turn.

  `opts`:

    * `:never_ask` — true for a free-text answer to a question: the read plays
      its best guess and never asks again (one round per turn);
    * `:act_min`, `:ask_below`, `:ask_below_raw`, `:runner_up`,
      `:quote_threshold` — override the config (and, when `JEV_CLARIFY_V2`
      is on, the v2 band set).

  On a Jev error or timeout the heuristic reads the text and the GM gets the
  typed summary. Raises what `TalesForge.Game.Intent.validate_player_action/2`
  raises for an unusable action.
  """
  @spec resolve(map(), String.t(), keyword()) :: outcome()
  def resolve(context, raw_action, opts \\ []) do
    case read(context, raw_action) do
      {:ok, reading, candidates, latency} ->
        %Read{
          context: context,
          raw_action: raw_action,
          opts: opts,
          reading: reading,
          candidates: candidates,
          latency_ms: latency
        }
        |> decide()
        |> with_meta(Path.meta(:jev, :ok))

      {:error, reason} ->
        fallback(context, raw_action, reason)
    end
  end

  defp with_meta({kind, action, gm, meta}, extra), do: {kind, action, gm, Map.merge(meta, extra)}

  defp with_meta({:ask, clarification, meta}, extra),
    do: {:ask, clarification, Map.merge(meta, extra)}

  # "I pay for a room and go to sleep" is clear: the payment now and the sleep
  # later (Reading.decode/3 reads it so). The game plays it with no
  # question. Gentry's playtest session 141e1b85 on 2026-10-13: Jev read it
  # as wait 0.83, spend 0.10, and the game asked "wait, or pay?".
  defp clear_lodging(:clarify, %{action: action}, raw_action) when action in [:spend, :buy] do
    if Rest.lodging_then_sleep?(raw_action), do: :act, else: :clarify
  end

  defp clear_lodging(band, _reading, _raw_action), do: band

  @doc """
  The decision for a Jev read (see `resolve/3`): pure apart from the
  clarification id. Exposed for tests and the eval.
  """
  @spec decide(Read.t()) :: outcome()
  def decide(%Read{reading: reading} = read) do
    band = decide_band(read)
    safety = safety(reading)

    if PlayerQuote.decline?(safety),
      do: decline(read, safety, reading_meta(reading, band, read.latency_ms)),
      else: decide_clear(read, band, safety)
  end

  # Clarify, ask whom an attack is for, or act.
  defp decide_clear(%Read{reading: reading} = read, band, safety) do
    with :act <- clarify_decision(read, band),
         %{} = clarification <- combat_target_question(read) do
      clarification = Map.put(clarification, "safety", safety_map(safety))
      meta = reading_meta(reading, band, read.latency_ms)
      {:ask, clarification, Map.merge(meta, %{"source" => "combat_target", "asked" => true})}
    else
      {:clarify, %Clarify{} = c} -> clarify(read, c, safety)
      nil -> act(read, band, safety)
    end
  end

  # The confidence band, with `opts` overriding the config; a free-text answer
  # (`never_ask`) plays its best guess instead of asking.
  defp decide_band(%Read{reading: reading, raw_action: raw_action, opts: opts} = read) do
    case Clarification.band(reading, band_opts(opts)) do
      :clarify -> if(Keyword.get(opts, :never_ask, false), do: :best_guess, else: :clarify)
      other -> other
    end
    |> clear_lodging(reading, raw_action)
    |> named_move(read)
  end

  # A move whose words name a place or a spot of the room exactly ("back to
  # the inn", "to the bar") is clear: the words settle it, so nothing is asked
  # (playtest session 39fcbc9d, 2026-10-21: both were asked and did not move).
  defp named_move(:clarify, %Read{reading: %{action: :move}} = read),
    do: if(World.place_or_spot?(read.context, read.raw_action), do: :act, else: :clarify)

  defp named_move(band, _read), do: band

  # The pure clarify decision (`TalesForge.Game.Intent.Clarify`); a free-text answer
  # to a question (`never_ask`) plays its best guess instead.
  defp clarify_decision(%Read{opts: opts} = read, band) do
    if Keyword.get(opts, :never_ask, false),
      do: :act,
      else:
        Clarify.decide(%Clarify.Input{
          reading: read.reading,
          candidates: read.candidates,
          context: read.context,
          words: read.raw_action,
          band: band,
          goods_min: Keyword.get(opts, :act_min, Config.intent_act_min_confidence())
        })
  end

  # Unclear: nothing moves. The action is words to the person who asks (or
  # none), and it carries the question for the GM to voice in character.
  defp clarify(%Read{reading: reading, raw_action: raw_action} = read, %Clarify{} = c, safety) do
    extraction = %TalesForge.Game.Structs.IntentExtraction{
      overall_intent: raw_action,
      actions: [%SingleAction{action_type: :speak, target: c.npc_id, parameters: %{}}],
      primary_index: 0,
      confidence: reading.confidence || 1.0,
      needs_clarification: false
    }

    action = Intent.validate_player_action(extraction, read.context)
    quote = PlayerQuote.decide(action, quote_read(raw_action, safety, read.opts))

    meta =
      reading
      |> reading_meta(:clarify, read.latency_ms)
      |> Map.merge(%{
        "source" => "jev",
        "asked" => true,
        "clarify" => c.candidates,
        "quote" => PlayerQuote.meta(quote)
      })

    log_decision(read, :clarify, quote)

    {:clarify, %{action | clarify: Clarify.to_map(c)}, %{gm_quote: quote.quote, gm_note: nil},
     meta}
  end

  defp act(%Read{reading: reading, raw_action: raw_action} = read, band, safety) do
    base_meta = reading_meta(reading, band, read.latency_ms)
    action = Intent.validate_player_action(reading.extraction, read.context)
    quote = PlayerQuote.decide(action, quote_read(raw_action, safety, read.opts))
    meta = Map.merge(base_meta, %{"source" => "jev", "quote" => PlayerQuote.meta(quote)})
    log_decision(read, band, quote)

    answer = %{
      action
      | offer_answer: offer_answer(Map.get(reading, :offer_answer)),
        offer_pick: Map.get(reading, :offer_pick)
    }

    {:act, answer, %{gm_quote: quote.quote, gm_note: nil}, meta}
  end

  # Something else offered in the narration is, for the open offer, neither.
  defp offer_answer(:other_offer), do: :other
  defp offer_answer(answer), do: answer

  # #281 item 6 (QA 2026-10-14 21:15): a bare "I attack" with people here asks
  # whom, before the turn. The GM was told to ask, but it narrated the attack
  # instead. A free-text answer (`never_ask`) is not asked again.
  defp combat_target_question(
         %Read{reading: %{action: :combat} = reading, context: context, raw_action: raw_action} =
           read
       ) do
    people = context_people(context)

    with false <- Keyword.get(read.opts, :never_ask, false),
         [_ | _] <- people,
         {:unclear, _names} <-
           Combat.target(reading.target, raw_action, context_world(context, people)) do
      Clarification.combat_target(reading, people, raw_action)
    else
      _ -> nil
    end
  end

  defp combat_target_question(%Read{}), do: nil

  defp context_people(context) do
    details = context["npc_details"] || %{}

    context
    |> Map.get("present_npcs", [])
    |> List.wrap()
    |> Enum.filter(&is_binary/1)
    |> Enum.map(fn id -> {id, get_in(details, [id, "name"]) || id} end)
  end

  # The scene of the context for `Combat.target/3`: the present people, and a
  # cast with their names.
  defp context_world(context, people) do
    world = %{
      "present_npcs" => Enum.map(people, &elem(&1, 0)),
      "location_id" => context["location_id"]
    }

    {world, Map.new(people, fn {id, name} -> {id, %GameCharacter{slug: id, name: name}} end)}
  end

  @doc """
  `:on` mode, a clicked option of a Jev question: plays that option's typed
  reading (no call). `pending` is the stored clarification.
  """
  @spec resolve_option(map(), map(), map()) :: outcome()
  def resolve_option(pending, option, context) do
    actions =
      pending
      |> Map.get("option_actions", [])
      |> Enum.at(option["action_index"] || 0)
      |> List.wrap()
      |> Enum.map(&SingleAction.decode/1)

    extraction = %TalesForge.Game.Structs.IntentExtraction{
      overall_intent: pending["overall_intent"] || pending["raw_action"] || "",
      actions: if(actions == [], do: [%SingleAction{action_type: :other}], else: actions),
      primary_index: 0,
      confidence: 1.0,
      needs_clarification: false
    }

    action = Intent.validate_player_action(extraction, context)
    safety = pending |> Map.get("safety") |> safety_from_map()

    quote =
      PlayerQuote.decide(action, %PlayerQuote{
        raw_action: pending["raw_action"] || "",
        safety: safety,
        threshold: Config.player_quote_min_benign_confidence()
      })

    meta = %{
      "mode" => "on",
      "source" => "clarification_option",
      "option" => option["id"],
      "quote" => PlayerQuote.meta(quote)
    }

    {:act, action, %{gm_quote: quote.quote, gm_note: nil},
     Map.merge(meta, Path.meta(:alias, :option))}
  end

  # Jev failed: the heuristic reads the text; no safety read, so a summary.
  defp fallback(context, raw_action, reason) do
    extraction = Intent.heuristic_intent(raw_action, context)
    action = Intent.validate_player_action(extraction, context)

    quote =
      PlayerQuote.decide(action, %PlayerQuote{
        raw_action: raw_action,
        threshold: Config.player_quote_min_benign_confidence(),
        no_read_reason: "jev_#{reason}"
      })

    meta =
      %{
        "mode" => "on",
        "source" => "heuristic_fallback",
        "jev_status" => Atom.to_string(reason),
        "quote" => PlayerQuote.meta(quote)
      }
      |> Map.merge(Path.meta(:fallback, reason))

    Logger.info(
      "jev intent fallback session=#{context["session_id"]} reason=#{reason} used=summary"
    )

    {:act, action, %{gm_quote: quote.quote, gm_note: nil}, meta}
  end

  # A request for real-world harm: no mechanics (the action becomes `other`
  # with no target, skill or plan), the GM gets the typed summary and a note to
  # decline in character, and the turn still resolves.
  defp decline(%Read{context: context, raw_action: raw_action, opts: opts}, safety, base_meta) do
    extraction = %TalesForge.Game.Structs.IntentExtraction{
      overall_intent: raw_action,
      actions: [%SingleAction{action_type: :other}],
      primary_index: 0,
      confidence: 1.0,
      needs_clarification: false
    }

    action = Intent.validate_player_action(extraction, context)
    quote = PlayerQuote.decide(action, quote_read(raw_action, safety, opts))

    meta =
      Map.merge(base_meta, %{
        "source" => "jev",
        "declined" => true,
        "quote" => PlayerQuote.meta(quote)
      })

    Logger.warning(
      "jev intent declined session=#{context["session_id"]} label=nefarious confidence=#{inspect(safety.confidence)}"
    )

    {:act, action, %{gm_quote: quote.quote, gm_note: "decline_nefarious"}, meta}
  end

  # What the GM's quote is decided from, with `opts` overriding the threshold.
  defp quote_read(raw_action, safety, opts),
    do: %PlayerQuote{
      raw_action: raw_action,
      safety: safety,
      threshold: Keyword.get(opts, :quote_threshold, Config.player_quote_min_benign_confidence())
    }

  # A flagged message (jailbreak, prompt injection) is a warning: play goes on
  # in-story with the typed summary, but someone should be able to find it.
  defp log_decision(%Read{context: context, reading: reading}, band, quote) do
    level = if reading.safety == :benign, do: :info, else: :warning

    Logger.log(
      level,
      "jev intent session=#{context["session_id"]} band=#{band} action=#{reading.action} " <>
        "confidence=#{inspect(reading.confidence)} used=#{quote.used} reason=#{quote.reason} " <>
        "label=#{quote.label}"
    )
  end

  defp band_opts(opts), do: Bands.configured(opts)

  # --- shared ----------------------------------------------------------------------

  defp safety(reading) do
    %{
      label: reading.safety,
      confidence: reading.safety_confidence,
      benign_probability: reading.benign_probability
    }
  end

  defp safety_map(safety) do
    %{
      "label" => safety.label && Atom.to_string(safety.label),
      "confidence" => safety.confidence,
      "benign_probability" => safety.benign_probability
    }
  end

  defp safety_from_map(%{"label" => label} = map) when is_binary(label) do
    %{
      label: if(label in PlayerQuote.labels(), do: String.to_existing_atom(label)),
      confidence: map["confidence"],
      benign_probability: map["benign_probability"]
    }
  end

  defp safety_from_map(_map), do: nil

  @doc """
  The reading as string-keyed `ai_calls.meta`: the typed reading, its raw and
  calibrated confidence, the top action probabilities, the band, the safety
  label and the calibration version.
  """
  @spec reading_meta(Reading.reading(), Clarification.decision(), non_neg_integer()) ::
          map()
  def reading_meta(reading, band, latency_ms) do
    %{
      "mode" => "on",
      "band" => Atom.to_string(band),
      "action" => Atom.to_string(reading.action),
      "target" => reading.target,
      "skill" => reading.skill,
      "later" => reading.later && Atom.to_string(reading.later),
      "later_target" => reading.later_target,
      "confidence" => reading.confidence,
      "raw_confidence" => Map.get(reading, :raw_confidence),
      "top2" =>
        reading.action_probabilities
        |> Enum.sort_by(fn {_label, p} -> -p end)
        |> Enum.take(2)
        |> Enum.map(fn {label, p} -> [Atom.to_string(label), Float.round(p / 1, 4)] end),
      "safety" => %{
        "label" => Atom.to_string(reading.safety),
        "confidence" => reading.safety_confidence,
        "benign_probability" => reading.benign_probability
      },
      "calibration" => Map.get(reading, :calibration),
      "latency_ms" => latency_ms,
      "cost_usd" => reading.cost
    }
  end
end
