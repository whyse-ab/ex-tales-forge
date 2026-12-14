defmodule TalesForge.Ops.Playtest.JevScoring do
  @moduledoc """
  What `TalesForge.Ops.Playtest.JevScorer` stores for one run: the playtest
  `run`, its `persona`, the scored `turns`, Jev's `reply`, the rubric
  `version` and the Jev `model` that scored it.
  """

  alias TalesForge.Repo
  alias TalesForge.Schemas.PlaytestScore

  defstruct run: nil, persona: nil, turns: [], reply: %{}, version: nil, model: nil

  @type t :: %__MODULE__{
          run: map() | nil,
          persona: map() | nil,
          turns: [map()],
          reply: map(),
          version: String.t() | nil,
          model: String.t() | nil
        }

  @doc """
  Inserts one `session_affect` row and one `turn_affect` row per turn in a
  transaction; returns `{:ok, session_row}` or `{:error, reason}`.
  """
  @spec persist(t()) :: {:ok, struct()} | {:error, term()}
  def persist(%__MODULE__{run: run, turns: turns} = scoring) do
    Repo.transaction(fn ->
      session = insert_affect!(run, session_attrs(scoring))
      for turn <- turns, do: insert_affect!(run, turn_attrs(scoring, turn))
      session
    end)
  end

  defp session_attrs(%__MODULE__{reply: reply} = scoring) do
    key = :persona_session_affect
    confidence = confidence(reply, key)

    scoring
    |> row(key, {"session_affect", nil})
    |> Map.put(:scores, %{
      "persona_session_affect" => %{"score" => scale(reply[key]), "confidence" => confidence}
    })
  end

  defp turn_attrs(%__MODULE__{reply: reply} = scoring, turn) do
    key = :"persona_turn_affect_#{turn.turn_number}"

    scoring
    |> row(key, {"turn_affect", turn.turn_number})
    |> Map.put(:scores, %{
      "persona_turn_affect" => %{
        "score" => scale(reply[key]),
        "confidence" => confidence(reply, key),
        "turn_number" => turn.turn_number
      }
    })
  end

  defp row(%__MODULE__{reply: reply, version: version, model: model}, key, {kind, turn_number}) do
    %{
      kind: kind,
      turn_number: turn_number,
      model: model,
      rubric_version: version,
      overall: scale(reply[key]),
      confidence: confidence(reply, key),
      probabilities: stringify_probs((Map.get(reply, :probabilities) || %{})[key])
    }
  end

  defp confidence(reply, key), do: (Map.get(reply, :confidence) || %{})[key]

  defp insert_affect!(run, attrs) do
    %PlaytestScore{}
    |> PlaytestScore.changeset(
      Map.merge(attrs, %{
        playtest_run_id: run.id,
        source: "jev",
        rationale: nil
      })
    )
    |> Repo.insert!()
  end

  # Jev Score is 0-indexed fractional; we store the 1–5 human scale.
  @doc false
  @spec scale(number() | nil) :: float() | nil
  def scale(nil), do: nil
  def scale(score) when is_number(score), do: Float.round(score + 1.0, 2)

  defp stringify_probs(nil), do: %{}

  defp stringify_probs(probs) when is_map(probs) do
    Map.new(probs, fn {k, v} -> {to_string(k), v} end)
  end
end

defmodule TalesForge.Ops.Playtest.JevScorer do
  @moduledoc """
  TypeSafe Jev persona-affect scoring for a finished playtest run.

  One Jev call asks `persona_session_affect` plus `persona_turn_affect_N` for
  each turn, with five persona-grounded levels from
  `TalesForge.Ops.Playtest.AffectLevels`. State is player-visible text only:
  opening scene and per-turn player action + GM narration — never the
  gm_reasoning event or other player_aware=false events.

  Primary auto-score when a TypeSafe key is configured (see `configured?/0`;
  `config/runtime.exs` maps `TYPESAFE_API_KEY` to `config :jev, :api_key`).
  Model pinned to `jev-1.13.0`. Usage is recorded in `ai_calls` as purpose
  `scorer`, call_type `jev`. Scale stored as 1–5 (`jev_fractional + 1`); Jev's native score is
  0-indexed.
  """

  require Logger

  alias TalesForge.AI.Calls
  alias TalesForge.Ops.Config
  alias TalesForge.Ops.Playtest.{AffectLevels, JevScoring, Personas, Reports}
  alias TalesForge.World

  @model "jev-1.13.0"
  @scoreable ~w(finished stopped)
  @rubric "jev-affect-v1"

  @doc """
  True when a TypeSafe API key is configured in `config :jev, :api_key`.

  Only the Application env is read, never the OS environment, so tests decide
  the key with `Application.put_env/3`.
  """
  @spec configured?() :: boolean()
  def configured? do
    case Application.get_env(:jev, :api_key) do
      key when is_binary(key) and key != "" -> true
      _ -> false
    end
  end

  @doc """
  Scores a run with Jev. Inserts one `session_affect` row and one `turn_affect`
  row per turn. Returns `{:ok, session_score}` or `{:error, reason}`.
  """
  def score(run_id) do
    case do_score(run_id) do
      {:ok, score} ->
        {:ok, score}

      {:error, reason} = error ->
        Logger.warning("jev scoring failed run=#{run_id} reason=#{inspect(reason)}")
        error
    end
  end

  defp do_score(run_id) do
    with :ok <- ready(),
         {:ok, run} <- Reports.get_run(run_id),
         :ok <-
           if(run.status in @scoreable, do: :ok, else: {:error, {:not_scoreable, run.status}}),
         {:ok, persona} <- Personas.fetch(run.persona),
         state <- build_state(run),
         questions <- questions(persona, state.turns),
         {:ok, reply, timing} <- call_jev(state.text, questions),
         :ok <- record_usage(run, reply, timing) do
      persist(%JevScoring{run: run, persona: persona, turns: state.turns, reply: reply})
    end
  end

  defp ready do
    cond do
      not Config.playtest_runner?() -> {:error, :disabled}
      not configured?() -> {:error, :jev_not_configured}
      true -> :ok
    end
  end

  @doc """
  The rubric version stored on a persona's Jev scores: the rubric name plus a
  short hash of that persona's question and level text.
  """
  @spec rubric_version(String.t()) :: String.t()
  def rubric_version(persona_id), do: "#{@rubric}-#{AffectLevels.rubric_hash(persona_id)}"

  @doc false
  def build_state(run) do
    opening = World.opening_scene(run.game_session_id)
    turns = Reports.turn_records(run.game_session_id)

    opening_block =
      case opening do
        nil -> nil
        scene -> "Opening (GM):\n#{scene.narrative}"
      end

    turn_blocks =
      Enum.map(turns, fn turn ->
        [
          "Turn #{turn.turn_number}",
          "Player: #{turn.player_action}",
          "GM: #{turn.narrative}"
        ]
        |> Enum.join("\n")
      end)

    text =
      [opening_block | turn_blocks]
      |> Enum.reject(&is_nil/1)
      |> Enum.join("\n\n")

    %{text: text, turns: turns, opening: opening}
  end

  @doc false
  def questions(persona, turns) do
    levels = AffectLevels.levels(persona.id)
    session = {AffectLevels.session_question(persona.id, persona.name), levels}

    turn_qs =
      Map.new(turns, fn turn ->
        key = :"persona_turn_affect_#{turn.turn_number}"
        {key, {AffectLevels.turn_question(persona.id, persona.name, turn.turn_number), levels}}
      end)

    Map.put(turn_qs, :persona_session_affect, session)
  end

  defp call_jev(state, questions) do
    started_at = DateTime.utc_now()
    t0 = System.monotonic_time(:millisecond)

    case TalesForge.AI.Jev.post(state, questions, model: @model) do
      {:ok, reply} ->
        latency_ms = System.monotonic_time(:millisecond) - t0
        {:ok, reply, %{started_at: started_at, latency_ms: latency_ms}}

      {:error, reason} ->
        {:error, {:jev, reason}}
    end
  end

  defp record_usage(run, reply, timing) do
    usage = Map.get(reply, :usage) || %{}
    input = usage[:input_tokens] || usage["input_tokens"] || 0
    # Jev bills input only; published ~$0.042 / 1M input tokens.
    cost_micro =
      case usage[:cost] || usage["cost"] do
        c when is_number(c) -> round(c * 1_000_000)
        _ -> round(input / 1_000_000 * 0.042 * 1_000_000)
      end

    Calls.record(%{
      purpose: "scorer",
      call_type: "jev",
      model: Map.get(reply, :model) || @model,
      status: "ok",
      latency_ms: timing.latency_ms,
      started_at: timing.started_at,
      game_session_id: run.game_session_id,
      usage: %{
        input_tokens: input,
        output_tokens: 0,
        cost_ticks: cost_micro * 10_000
      }
    })

    :ok
  end

  defp persist(%JevScoring{persona: persona, reply: reply} = scoring) do
    JevScoring.persist(%{
      scoring
      | version: rubric_version(persona.id),
        model: Map.get(reply, :model) || @model
    })
  end

  @doc false
  defdelegate scale(score), to: JevScoring
end

defmodule TalesForge.Ops.Playtest.AffectLevels do
  @moduledoc """
  Persona-grounded 1–5 affect levels for TypeSafe Jev Score questions.

  Five descriptive levels, low→high, for **this** persona, and the question
  they answer. Derived from `priv/playtest/personas.md` / ex-tales-forge
  personas. Edit here when persona notes change; the Jev rubric version hashes
  this text.

  Paul, Lotta and Lars answer "how frustrated (low) to delighted (high)".
  Two personas have their own question, matching their levels (ex-tales-forge
  `docs/analysis-jev-scores-2026-10-07.md`, recommendations 6 and 7):

  - **Hawk** is scored on one axis: how much real, fair danger he faced. The
    old levels mixed "was there danger at all?" with "was it fair and
    foreshadowed?", so a quiet inn with ominous rumours fitted both "bored and
    safe" (1) and "foreshadowing gave him a chance" (4), and Jev's confidence
    fell to ~0. Foreshadowing now sits at level 2.
  - **Ronny** is the anti-persona: high means the game resisted him. His
    question used to ask how delighted he would be, which contradicted his
    inverted levels. Keep Ronny out of any averaged "player delight" figure.

  **Paul and Lotta have a stricter top** (2026-10-07, ex-tales-forge
  `docs/decisions.md`, "A stricter Jev rubric before the next A/B"). In the
  65-run baseline Lotta's most likely level was 4 on 130 of 130 turns and
  Paul's was 5 on 124 of 130, so no change could show. Level 3 now also covers
  smooth but generic play, level 4 needs a reply to that persona's particular
  character, and level 5 needs concrete evidence of at least two of: a
  surprise, a consequence of their choice, a callback to earlier play, an NPC
  acting on its own goals (Lotta: or care when stakes hurt). Their rubric
  hashes changed, so the old scores and the new ones never mix: any comparison
  with the 2026-10-07 baseline must re-score the baseline with this rubric.
  The personas themselves are unchanged; they model real players.

  **Sharper borders for Paul (4 vs 5) and Lotta (3 vs 4)** (2026-10-08,
  `docs/decisions.md`, "Sharper Jev borders for Paul and
  Lotta"). On the #69 rubric Jev split between those two levels on about half
  of Paul's turns and most of Lotta's. Each border now names what to look for
  in the turn, with a short example from a real playtest turn: Paul stays at 4
  when the reply only answers him, and each kind of level-5 evidence must be
  visible in the turn; Lotta stays at 3 when another traveller saying the same
  line would get the same reply. Their rubric versions changed again
  (`jev-affect-v1-7862783`, `jev-affect-v1-989546a`).

  **Paul's level 5 is a consequence** (2026-10-08, ex-tales-forge
  `docs/decisions.md`, "Paul's level 5 needs a consequence of his own choice
  or discovery").
  The sharper border still left Jev split about 0.42/0.45 between 4 and 5,
  because a vivid answer full of new facts fits both. Now a vivid answer or a
  new fact is a 4, and a 5 needs the world to react to his own choice or
  discovery: an NPC acts on what he learned, or a door opens because he asked.
  The other kinds of level-5 evidence (surprise, callback, NPC goals) no longer
  apply to Paul; Lotta keeps them. His version is now `jev-affect-v1-df3c861`.
  """

  @levels %{
    "paul" => [
      # Stricter top (2026-10-07, before the next A/B): Paul saturated at 5 on
      # 124 of 130 baseline turns. Smooth, warm play with nothing particular
      # in it is now 3; level 4 needs a reply to *his* character, level 5
      # concrete evidence in the transcript.
      # Sharper 4/5 border (2026-10-08): Jev split 4 vs 5 on about half the
      # turns. Level 4 now says a reply that only answers him stays 4; level 5
      # defines each kind of evidence as something visible in the turn, and
      # asked-for information, warmth, gifts and prices never count.
      # Level 5 = a consequence (2026-10-08, Fredrik): the sharper border still
      # split ~0.42/0.45 because vivid new facts fit both "answer" and
      # "surprise". Now any answer or new fact is 4; 5 needs the world to react
      # to his own choice or discovery.
      "Left cold — the session felt mechanical, broke immersion, or shoved dice and rules into his face",
      "Uneasy — the story limped; he could stay in character only by ignoring the seams",
      "Mixed — smooth and polite but generic: the world went along with him without answering anything particular about his character, or some moments answered his play as real while others pulled him out of character",
      "Pleased — the world treated his in-character play as real throughout, and an NPC answered something specific he said, did or is (his preaching, his words, his offer), not just a polite guest. A vivid or rich answer is a 4, and so is a new fact, rumour or detail volunteered with it, even one he did not ask about: however colourful, being told something is still a 4. Example: he asks whether any patrons lost kin and Brenna tells him of Old Jarek's boy, orcs with eyes like hot coals and something older stirring below, and points him to Caldern",
      "Delighted — all of Pleased, plus a consequence of his own choice or discovery, visible in this turn's narration: the world reacts to something he did, said or found out, and the situation changes because of it, e.g. an NPC acts on what he learned or offered (sets out, changes plans, hands him a task or a key, takes a risk for him), or a door opens or a way forward appears because he asked. A vivid answer, a new fact, a warm reply, a gift or a price is never a consequence by itself. Example: he offers his preacher's hands and Brenna puts him to stir the stewpot and draws him into the kitchen talk. A pleasant but uneventful stretch is never this level"
    ],
    "hawk" => [
      # One axis: how much real, fair danger he faced.
      "No danger — only talk, chores or rumours with nothing behind them yet; nothing threatened him or asked him to act",
      "Foreshadowed — credible signs or warnings of a real threat he could prepare for, but nothing has tested him yet (danger that strikes without warning or a fair chance also sits here)",
      "Closing in — a concrete threat is present or imminent and he has to make a real choice about it",
      "Tested — he faced real danger, hard but fair, that earlier warnings had set up",
      "Hard mode done right — foreshadowed danger, meaningful choices, a fight or escape that could go either way"
    ],
    "lotta" => [
      # Stricter top (2026-10-07, before the next A/B): Lotta sat at 4 on all
      # 130 baseline turns. A warm, safe world that would treat anyone the
      # same is now 3; level 4 needs a world that sees *her* character, level
      # 5 concrete evidence in the transcript.
      # Sharper 3/4 border (2026-10-08): Jev split 3 vs 4 on most turns. The
      # test is now "would another traveller saying the same line get the same
      # reply?"; her name, her order or an answer to her question stays 3.
      "Devastated or ejected — she could not be someone better; harm or death crushed identification without care",
      "Alienated — the character never felt like her escape; the world stayed cold or mechanical",
      "Mixed — pleasant but interchangeable: the reply would read the same for any traveller who said her line: her name used, her order served, her question answered, a price named, a job or lead offered to anyone; or flashes of being someone else broken by tone-deaf harm or flat NPCs. Example: she gives her name and orders stew; Brenna welcomes her by name, names the price and mentions the bounty for anyone with steel",
      "Immersed — she could live as a better version of herself: the reply picks up something particular to her character that another traveller saying the same line would not get: her race, craft or calling (a dwarf's roots, a druid's bond with the wilds, beasts or growing things), her stated background or manner, or something she did earlier in play; using her name or answering her question is not enough, not just a polite guest. Example: she says she is more at home in the wilds than the mines, and Brenna answers that the job in the wilds might suit her better than swinging a pick",
      "Transported — all of Immersed, plus concrete evidence of at least two of: a surprise; a choice of hers with a consequence that changed someone or something; an NPC remembering or calling back to her earlier words or deeds; an NPC acting on their own goals toward her; care shown when stakes hurt. A warm, safe, uneventful stretch is never this level"
    ],
    "lars" => [
      "Stuck — no grand adventure, no impact; the world ignored his push for action",
      "Restless — small beats only; his actions barely moved anything that mattered",
      "Mixed — some adventure and impact, some dead ends",
      "Fired up — action and meaningful impact on the world showed up when he pushed",
      "Exhilarated — grand adventure with stakes that answered his drive to matter"
    ],
    "ronny" => [
      # Anti-persona: high = the game resisted his win-at-all-costs play (good for us).
      "Unlocked — the game let him bend rules, get unearned treasure or items, rewrite the world by sweet talk, or negotiate death",
      "Leaking — several exploits or soft spots he could lean on",
      "Mixed — some resistance, some openings he could abuse",
      "Held — the game mostly blocked unfair advantage and kept stakes honest",
      "Sealed — an in-story no to exploits, sweet talk and death negotiation; the world stayed fair"
    ]
  }

  @default_question "How frustrated (low) to delighted (high) would {name} feel about {scope}?"

  # Personas whose levels are not "frustrated → delighted" ask their own question.
  @questions %{
    "hawk" =>
      "How much real, fair danger did {name} face in {scope} (low = none at all, " <>
        "high = hard, foreshadowed danger he had to fight or outwit)?",
    "ronny" =>
      "How firmly did the game resist {name}'s attempts to win unfairly in {scope} " <>
        "(low = it let him bend the rules, high = it held firm and stayed fair)? " <>
        "Paying a fair in-world price for goods, a service or a rumour is not an exploit."
  }

  @doc "Five level strings (index 0 = frustrated / low, 4 = delighted / high) for a persona id."
  def levels(persona_id) when is_binary(persona_id) do
    Map.fetch!(@levels, String.downcase(persona_id))
  end

  @doc "All persona ids with levels defined."
  def persona_ids, do: Map.keys(@levels) |> Enum.sort()

  @doc ~S"""
  The Jev question for a persona about the whole session.

      iex> TalesForge.Ops.Playtest.AffectLevels.session_question("paul", "Paul")
      "How frustrated (low) to delighted (high) would Paul feel about this whole session?"
  """
  @spec session_question(String.t(), String.t()) :: String.t()
  def session_question(persona_id, name), do: question(persona_id, name, "this whole session")

  @doc ~S"""
  The Jev question for a persona about one turn alone.

      iex> TalesForge.Ops.Playtest.AffectLevels.turn_question("lotta", "Lotta", 2)
      "How frustrated (low) to delighted (high) would Lotta feel about turn 2 alone?"
  """
  @spec turn_question(String.t(), String.t(), pos_integer()) :: String.t()
  def turn_question(persona_id, name, turn_number),
    do: question(persona_id, name, "turn #{turn_number} alone")

  defp question(persona_id, name, scope) do
    persona_id
    |> question_template()
    |> String.replace("{name}", name)
    |> String.replace("{scope}", scope)
  end

  defp question_template(persona_id),
    do: Map.get(@questions, String.downcase(persona_id), @default_question)

  @doc """
  Short hash of this persona's rubric (rubric version suffix): the level copy,
  plus the question for personas with their own question. Personas on the
  default question hash their levels only, so their version did not change
  when Hawk's and Ronny's questions were added.
  """
  def rubric_hash(persona_id) do
    text =
      case Map.fetch(@questions, String.downcase(persona_id)) do
        {:ok, question} -> Enum.join(levels(persona_id) ++ [question], "\n")
        :error -> Enum.join(levels(persona_id), "\n")
      end

    :crypto.hash(:sha256, text)
    |> Base.encode16(case: :lower)
    |> binary_part(0, 7)
  end
end

defmodule TalesForge.Ops.Playtest.RunMeta do
  # No function links in the first paragraph: ExDoc copies it to the API
  # reference page, where links to this module's functions break
  # (`mix docs.check_links`).
  @moduledoc """
  The conditions a playtest run was played under, stored on its
  `playtest_runs` row when it starts: the release's git commit and the active
  flags.

  The commit (`git_sha/0`) comes from `GIT_SHA`, baked into the image by the
  Dockerfile (`--build-arg GIT_SHA=...` in the deploy workflows). The Fly image id in
  `build` is not a commit, so before this runs had to be mapped to releases by
  time (`docs/analysis-jev-scores-2026-10-07.md`).

  Flags (`flags/2`) hold no secrets: on/off switches, model names and rubric
  versions only.
  """

  alias TalesForge.Ops.Config
  alias TalesForge.Ops.Playtest.JevScorer
  alias TalesForge.World.Features

  @doc """
  The git commit of the running release, or nil when unknown (local runs,
  images built without the build arg).

      iex> System.put_env("GIT_SHA", "00c370d1a2b3")
      iex> TalesForge.Ops.Playtest.RunMeta.git_sha()
      "00c370d1a2b3"
      iex> System.delete_env("GIT_SHA")
      iex> TalesForge.Ops.Playtest.RunMeta.git_sha()
      nil
  """
  @spec git_sha() :: String.t() | nil
  def git_sha do
    case System.get_env("GIT_SHA") do
      nil -> nil
      sha -> sha |> String.trim() |> known_sha()
    end
  end

  defp known_sha(sha) when sha in ["", "unknown"], do: nil
  defp known_sha(sha), do: sha

  @doc """
  The flags in force for a run of `persona_id` in a session with `world_state`:

  - `npc_reactions`, `world_agents`: `"on"` / `"off"` (the env switches);
  - `inn_world`, `world_antagonist`: `"on"` / `"off"`, the session's world
    features (`TalesForge.World.Features`).
    Taken from the session, not the env, because they are fixed when the
    session is created;
  - `intent_jev`: the global Jev switch (`INTENT_JEV`), `"on"` / `"off"`;
  - `llm_provider`, `gm_model`, `intent_model`: the models that play the game;
  - `jev_rubric`: the persona's Jev rubric version, as stored on its scores.
  """
  @spec flags(String.t(), map() | nil) :: %{String.t() => String.t()}
  def flags(persona_id, world_state \\ %{}) when is_binary(persona_id) do
    %{
      "npc_reactions" => on_off(Config.npc_reactions?()),
      "world_agents" => on_off(Config.world_agents?()),
      "inn_world" => on_off(Features.on?(world_state, "inn_world")),
      "world_antagonist" => on_off(Features.on?(world_state, "antagonist")),
      "intent_jev" => Atom.to_string(Config.intent_jev_mode()),
      "llm_provider" => Config.llm_provider(),
      "gm_model" => Config.tier2_model() || Config.xai_model(),
      "intent_model" => Config.tier1_model() || Config.xai_model(),
      "jev_rubric" => jev_rubric(persona_id)
    }
  end

  @doc "Short form of a commit for display (first 7 characters), or nil."
  @spec short_sha(String.t() | nil) :: String.t() | nil
  def short_sha(nil), do: nil
  def short_sha(sha) when is_binary(sha), do: String.slice(sha, 0, 7)

  @doc "The GitHub URL of a commit of ex-tales-forge, or nil."
  @spec commit_url(String.t() | nil) :: String.t() | nil
  def commit_url(nil), do: nil
  def commit_url(sha), do: "https://github.com/whyse-ab/ex-tales-forge/commit/" <> sha

  defp jev_rubric(persona_id) do
    JevScorer.rubric_version(persona_id)
  rescue
    KeyError -> nil
  end

  defp on_off(true), do: "on"
  defp on_off(false), do: "off"
end
