defmodule TalesForge.Ops.Playtest.Runner do
  @moduledoc """
  Plays a new session as a persona bot in an adventure module, through the same
  paths a player uses, until the session ends, the character dies, a cap or
  timeout stops it, or the turn limit is reached. Each run is a `playtest_runs` row,
  scored by `TalesForge.Ops.Playtest.Scorer` when it finishes or stops. Its skill
  growth (`TalesForge.Ops.Playtest.Growth`) is stored on the run when it ends.

  Off unless `PLAYTEST_RUNNER_ENABLED=true`; never set it in production. On playtest:

      bin/ex_tales_forge rpc 'TalesForge.Ops.Playtest.Runner.start("paul", "tin_valley") |> IO.inspect()'
      bin/ex_tales_forge rpc 'TalesForge.Ops.Playtest.Runner.status("RUN_ID") |> IO.inspect()'

  One run at a time per node. The bot sees only `TalesForge.Ops.Playtest.PlayerView`.
  """

  require Logger

  import Ecto.Query

  alias TalesForge.AI.Calls
  alias TalesForge.AI.LLM
  alias TalesForge.Ops.Config

  alias TalesForge.Ops.Playtest.{
    Growth,
    PersonaCharacters,
    Personas,
    PlayerView,
    Reports,
    RunMeta,
    Scorer
  }

  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo
  alias TalesForge.Schemas.PlaytestRun

  @supervisor TalesForge.Ops.Playtest.Supervisor
  @default_turn_limit 15
  @default_turn_timeout_ms 180_000
  # Oban attempts per turn or scene job; a failure before the last one is retried.
  @job_attempts 3
  @max_clarifications 2
  @poll_ms 5_000

  defmodule Wait do
    @moduledoc false
    # One wait for a job's event: the `kind` (`:scene` or `{:turn, before}`),
    # the monotonic `deadline` and the job failures seen so far.
    defstruct [:kind, :deadline, failures: 0]
  end

  defmodule Message do
    @moduledoc false
    # What the persona sends: the text, the submit options and how many
    # clarifications this move has had.
    defstruct [:text, opts: [], clarifications: 0]
  end

  @stops %{
    ended: {"finished", "ended"},
    turn_limit: {"finished", "turn_limit"},
    spend_cap: {"stopped", "spend_cap"},
    persona_cap: {"stopped", "persona_cap"},
    dead: {"stopped", "dead"},
    timeout: {"stopped", "timeout"}
  }

  @doc """
  Starts a run and returns `{:ok, run_id}` at once.

  Options: `:turn_limit` (default #{@default_turn_limit}), `:turn_timeout_ms`
  (per turn or scene, default #{@default_turn_timeout_ms}), `:notes` and
  `:character`: `:persona` (default) plays the character the persona created
  (`TalesForge.Ops.Playtest.PersonaCharacters`), `:default` the pack's default
  character (Elara). A persona without a pick plays the default character.
  """
  def start(persona_id, module, opts \\ []) do
    with :ok <- check_enabled(),
         {:ok, persona} <- Personas.fetch(persona_id),
         :ok <- check_module(module) do
      :global.trans({__MODULE__, self()}, fn -> start_run(persona, module, opts) end)
    end
  end

  def status(run_id) do
    with {:ok, id} <- Ecto.UUID.cast(run_id),
         %PlaytestRun{} = run <- Repo.get(PlaytestRun, id) do
      {:ok,
       run
       |> Map.take([
         :id,
         :game_session_id,
         :persona,
         :module,
         :build,
         :git_sha,
         :flags,
         :status,
         :stop_reason,
         :turns_played,
         :turn_limit,
         :started_at,
         :finished_at,
         :notes,
         :game_ms,
         :persona_calls,
         :persona_ms,
         :persona_input_tokens,
         :persona_output_tokens,
         :persona_cost_micro_usd
       ])
       |> Map.put(:growth, live_growth(run))
       |> Map.put(
         :game_cost_usd,
         Calls.total_cost_for_session(run.game_session_id) / 1_000_000
       )
       |> Map.put(:metrics, Reports.metrics_summary(run.game_session_id))}
    else
      _ -> {:error, :not_found}
    end
  end

  @doc "Polls `status/1` until the run is no longer running."
  def await(run_id, timeout_ms, poll_ms \\ 1_000) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    do_await(run_id, deadline, poll_ms)
  end

  defp do_await(run_id, deadline, poll_ms) do
    case status(run_id) do
      {:ok, %{status: "running"}} ->
        if System.monotonic_time(:millisecond) >= deadline do
          {:error, :timeout}
        else
          Process.sleep(poll_ms)
          do_await(run_id, deadline, poll_ms)
        end

      other ->
        other
    end
  end

  def modules do
    Application.app_dir(:ex_tales_forge, "priv/adventures") |> File.ls!() |> Enum.sort()
  end

  defp check_enabled, do: if(Config.playtest_runner?(), do: :ok, else: {:error, :disabled})

  defp check_module(module),
    do: if(module in modules(), do: :ok, else: {:error, :unknown_module})

  defp start_run(persona, module, opts) do
    if Task.Supervisor.children(@supervisor) == [] do
      fail_interrupted_runs()
      launch(persona, module, opts)
    else
      {:error, :already_running}
    end
  end

  defp launch(persona, module, opts) do
    with {:ok, character, description} <- persona_character(persona, module, opts),
         {:ok, session} <-
           %{
             name: "Playtest: #{persona.name} · #{module}",
             adventure_id: module,
             controller: "bot",
             controller_ref: persona.id
           }
           |> put_character(character)
           |> TalesForge.Game.create_session(),
         {:ok, run} <- insert_run(session, run_attrs(persona, module, opts)),
         play_opts = Keyword.put(opts, :character_description, description),
         {:ok, _pid} <-
           Task.Supervisor.start_child(@supervisor, fn -> play(run, persona, play_opts) end) do
      Logger.info("playtest run started run=#{run.id} persona=#{persona.id} module=#{module}")
      {:ok, run.id}
    end
  end

  defp persona_character(persona, module, opts) do
    with :persona <- Keyword.get(opts, :character, :persona),
         %{} = pick <- PersonaCharacters.pick(persona.id),
         {:ok, character} <- PersonaCharacters.build(persona.id, module) do
      {:ok, character, PersonaCharacters.describe(pick)}
    else
      {:error, reason} -> {:error, {:persona_character, reason}}
      _default -> {:ok, nil, nil}
    end
  end

  defp put_character(attrs, nil), do: attrs
  defp put_character(attrs, character), do: Map.put(attrs, :character, character)

  # Rows left "running" by a restart or crash: no task on this node plays them.
  defp fail_interrupted_runs do
    from(r in PlaytestRun, where: r.status == "running")
    |> Repo.update_all(set: [status: "failed", stop_reason: "error", finished_at: now()])
  end

  defp run_attrs(persona, module, opts) do
    %{
      persona: persona.id,
      module: module,
      turn_limit: Keyword.get(opts, :turn_limit, @default_turn_limit),
      notes: opts[:notes]
    }
  end

  defp insert_run(session, attrs) do
    %PlaytestRun{}
    |> PlaytestRun.changeset(
      Map.merge(attrs, %{
        game_session_id: session.id,
        build: build(),
        git_sha: RunMeta.git_sha(),
        flags: RunMeta.flags(attrs.persona, session.world_state),
        status: "running",
        started_at: now()
      })
    )
    |> Repo.insert()
  end

  defp build do
    [Application.spec(:ex_tales_forge, :vsn), System.get_env("FLY_IMAGE_REF")]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" ")
  end

  defp play(run, persona, opts) do
    TalesForge.Game.subscribe(run.game_session_id)

    state = %{
      run: run,
      system: Personas.system_prompt(persona, opts[:character_description]),
      timeout_ms: Keyword.get(opts, :turn_timeout_ms, @default_turn_timeout_ms),
      turns_played: 0
    }

    stop =
      try do
        loop(state)
      rescue
        e -> {:error, Exception.message(e)}
      catch
        kind, value -> {:error, {kind, value}}
      end

    finish(run, stop, opts)
  end

  defp loop(%{turns_played: played, run: %{turn_limit: limit}}) when played >= limit,
    do: :turn_limit

  defp loop(state) do
    with :ok <- ready_scene(state),
         {:ok, state} <- play_turn(state) do
      loop(state)
    end
  end

  defp ready_scene(state) do
    session = TalesForge.Game.get_session!(state.run.game_session_id)

    cond do
      session.status == "dead" ->
        :dead

      session.status == "completed" ->
        :ended

      TalesForge.Game.needs_scene?(session.world_state) ->
        timed(state, fn -> describe_scene(state, session) end)

      true ->
        :ok
    end
  end

  defp describe_scene(state, session) do
    with {:ok, _} <- TalesForge.Game.ensure_scene(session), do: await_event(state, :scene)
  end

  defp play_turn(state) do
    with :ok <- gm_opened(state),
         {:ok, action} <- persona_move(state, nil) do
      submit(state, %Message{text: action})
    end
  end

  # The GM always opens; the persona only ever responds. ready_scene/1 has
  # already waited for the opening scene job, so this is a guard: never let
  # the persona make the first move into a session without an opening.
  defp gm_opened(state) do
    if TalesForge.World.opening_scene(state.run.game_session_id),
      do: :ok,
      else: {:error, :no_opening_scene}
  end

  defp submit(state, %Message{text: text, opts: opts, clarifications: clarifications} = message) do
    turns_before = turn_count(state)

    case timed(state, fn ->
           TalesForge.Game.submit_message(state.run.game_session_id, text, opts)
         end) do
      {:ok, %{status: :processing}} ->
        state
        |> timed(fn -> await_event(state, {:turn, turns_before}) end)
        |> after_turn(state)

      {:ok, %{status: :clarification, clarification: clarification}} ->
        clarify(state, clarification, clarifications + 1)

      {:error, :needs_scene} ->
        with :ok <- ready_scene(state), do: submit(state, message)

      {:error, :dead} ->
        :dead

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp clarify(state, clarification, count) do
    with {:ok, action, option_id} <- persona_answer(state, clarification) do
      options = clarification["options"] || []
      base = [clarification_id: clarification["clarification_id"]]

      case Enum.find(options, &(&1["id"] == option_id)) || forced_option(options, count, action) do
        # The option label goes in as the player's text, as a typed answer would.
        %{"id" => id, "label" => label} ->
          submit(state, %Message{
            text: label,
            opts: [{:option_id, id} | base],
            clarifications: count
          })

        nil ->
          submit(state, %Message{text: action, opts: base, clarifications: count})
      end
    end
  end

  defp forced_option(options, count, action) do
    if count > @max_clarifications or String.trim(action) == "", do: List.first(options)
  end

  defp after_turn({:completed, payload}, state) do
    played = state.turns_played + 1
    update_run(state.run, Map.put(persona_totals(state.run), :turns_played, played))

    case Map.get(payload, :session_status) do
      "dead" -> :dead
      "completed" -> :ended
      _ -> {:ok, %{state | turns_played: played}}
    end
  end

  defp after_turn(stop, _state), do: stop

  defp persona_move(state, clarification) do
    with {:ok, action, _option_id} <- persona_answer(state, clarification), do: {:ok, action}
  end

  defp persona_answer(state, clarification) do
    user =
      PlayerView.render(
        state.run.game_session_id,
        clarification,
        {state.turns_played + 1, state.run.turn_limit}
      )

    case LLM.complete_persona(state.system, user,
           session_id: state.run.game_session_id,
           turn_number: state.turns_played + 1
         ) do
      {:ok, %{"action" => action} = move} when is_binary(action) ->
        {:ok, action, move["option_id"]}

      {:ok, move} ->
        {:error, {:invalid_persona_move, move}}

      {:error, {:spend_cap, :persona_run}} ->
        :persona_cap

      {:error, {:spend_cap, _kind}} ->
        :spend_cap

      {:error, reason} ->
        {:error, reason}
    end
  end

  # Waits for the job's PubSub event. Every @poll_ms it also checks the database,
  # in case the job ran on a node whose broadcasts this one does not get.
  #
  # A turn_completed counts only if it is for a turn after `turns_before`. When
  # the database poll settles a turn first, that turn's own broadcast arrives
  # later and sits in the mailbox; taken as the next turn's completion, it made
  # the persona move while the next turn was still running, so the same turn
  # was narrated twice and one copy failed on the unique turn number.
  @doc false
  def await_event(state, kind) do
    deadline = System.monotonic_time(:millisecond) + state.timeout_ms
    wait_for(state, %Wait{kind: kind, deadline: deadline})
  end

  defp wait_for(state, %Wait{} = wait) do
    remaining = wait.deadline - System.monotonic_time(:millisecond)

    # on_message/3 takes any message, as the old catch-all clause did.
    receive do
      message -> on_message(state, wait, message)
    after
      max(min(remaining, @poll_ms), 0) -> poll(state, wait, remaining)
    end
  end

  defp on_message(_state, %Wait{kind: :scene}, {:scene_completed, _payload}), do: :ok

  defp on_message(state, %Wait{kind: kind} = wait, {:turn_completed, payload})
       when is_tuple(kind) do
    if fresh_turn?(state, kind, payload),
      do: {:completed, payload},
      else: wait_for(state, wait)
  end

  defp on_message(state, %Wait{kind: :scene} = wait, {:scene_failed, reason}),
    do: failed(state, wait, reason)

  defp on_message(state, %Wait{kind: kind} = wait, {:turn_failed, reason}) when is_tuple(kind),
    do: failed(state, wait, reason)

  defp on_message(state, wait, _other), do: wait_for(state, wait)

  # No event within the poll interval: the database may have settled it.
  defp poll(state, %Wait{} = wait, remaining) do
    cond do
      result = settled(state, wait.kind) -> result
      remaining <= @poll_ms -> :timeout
      true -> wait_for(state, wait)
    end
  end

  defp fresh_turn?(_state, {:turn, turns_before}, %{turn_count: n}) when is_integer(n),
    do: n > turns_before

  defp fresh_turn?(state, {:turn, turns_before}, _payload), do: turn_count(state) > turns_before

  defp failed(_state, _wait, {:spend_cap, _cap}), do: :spend_cap

  defp failed(_state, %Wait{failures: failures}, reason) when failures + 1 >= @job_attempts,
    do: {:error, reason}

  defp failed(state, %Wait{} = wait, _reason),
    do: wait_for(state, %{wait | failures: wait.failures + 1})

  defp settled(state, :scene) do
    session = TalesForge.Game.get_session!(state.run.game_session_id)
    if not TalesForge.Game.needs_scene?(session.world_state), do: :ok
  end

  defp settled(state, {:turn, turns_before}) do
    if turn_count(state) > turns_before do
      session = TalesForge.Game.get_session!(state.run.game_session_id)
      {:completed, %{session_status: session.status}}
    end
  end

  defp turn_count(state) do
    Repo.aggregate(
      from(t in Turn, where: t.game_session_id == ^state.run.game_session_id),
      :count
    )
  end

  # Stored when the run ends; worked out from the turns while it runs.
  defp live_growth(%PlaytestRun{growth: growth}) when growth != %{}, do: growth
  defp live_growth(run), do: Growth.for_session(run.game_session_id)

  defp finish(run, stop, opts) do
    {status, stop_reason, error} =
      case stop do
        {:error, reason} ->
          {"failed", "error", reason}

        stop ->
          @stops |> Map.fetch!(stop) |> then(fn {status, reason} -> {status, reason, nil} end)
      end

    if error, do: Logger.error("playtest run failed run=#{run.id} reason=#{inspect(error)}")

    update_run(
      run,
      Map.merge(persona_totals(run), %{
        status: status,
        stop_reason: stop_reason,
        finished_at: now(),
        notes: notes(run.notes, error),
        growth: Growth.for_session(run.game_session_id)
      })
    )

    Logger.info("playtest run done run=#{run.id} status=#{status} stop_reason=#{stop_reason}")
    if status != "failed" and Keyword.get(opts, :auto_score, true), do: auto_score(run)
  end

  # A scoring failure is logged and leaves the run as it is; it can be re-scored.
  defp auto_score(run) do
    Scorer.score(run.id)
  rescue
    e -> Logger.warning("playtest scoring crashed run=#{run.id} #{Exception.message(e)}")
  end

  defp notes(notes, nil), do: notes

  defp notes(notes, error) do
    [notes, "error: " <> String.slice(inspect(error), 0, 500)]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n")
  end

  # Game time only: the persona's think time is measured apart, from its ai_calls.
  defp timed(state, fun) do
    started = System.monotonic_time(:millisecond)
    result = fun.()
    ms = System.monotonic_time(:millisecond) - started

    from(r in PlaytestRun, where: r.id == ^state.run.id)
    |> Repo.update_all(inc: [game_ms: ms])

    result
  end

  defp persona_totals(run) do
    totals = Calls.persona_totals(run.game_session_id)

    %{
      persona_calls: totals.calls,
      persona_ms: totals.latency_ms,
      persona_input_tokens: totals.input_tokens,
      persona_output_tokens: totals.output_tokens,
      persona_cost_micro_usd: totals.cost_micro_usd
    }
  end

  defp update_run(run, attrs) do
    PlaytestRun
    |> Repo.get!(run.id)
    |> PlaytestRun.changeset(attrs)
    |> Repo.update!()
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second)
end

defmodule TalesForge.Ops.Playtest.Growth do
  @moduledoc """
  How fast the character grew in a playtest run: per skill, the rolls, the
  Learning Points gained, the improvement attempts and the improvements made
  (LP spent on attempts and training; for the
  baseline variant, rest rolls), from the session's turns. The runner stores it on the run's
  `growth` when the run ends, so the Jev baseline shows the growth pace.
  """

  import Ecto.Query

  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo

  @typedoc "Growth of one run: `skills` per skill plus totals."
  @type t :: %{required(String.t()) => term()}

  @doc "Growth for a session, from its turns in order."
  @spec for_session(Ecto.UUID.t()) :: t()
  def for_session(session_id) do
    Turn
    |> where([t], t.game_session_id == ^session_id)
    |> order_by(:turn_number)
    |> select([t], t.mechanical_resolution)
    |> Repo.all()
    |> summarize()
  end

  @doc """
  Growth from a list of turns' `mechanical_resolution` maps.

      iex> TalesForge.Ops.Playtest.Growth.summarize([
      ...>   %{"skill" => "stealth", "lp_awarded" => 1.0},
      ...>   %{"skill" => "stealth", "lp_awarded" => 0.5,
      ...>     "improvements" => [%{"skill" => "stealth", "improved" => true}]}
      ...> ])
      %{
        "skills" => %{
          "stealth" => %{"rolls" => 2, "lp_gained" => 1.5, "attempts" => 1, "improvements" => 1}
        },
        "rolls" => 2,
        "lp_gained" => 1.5,
        "attempts" => 1,
        "improvements" => 1
      }
  """
  @spec summarize([map() | nil]) :: t()
  def summarize(resolutions) when is_list(resolutions) do
    skills =
      Enum.reduce(resolutions, %{}, fn res, acc ->
        res = res || %{}
        acc |> add_roll(res) |> add_improvements(res)
      end)

    totals =
      for key <- ~w(rolls lp_gained attempts improvements), into: %{} do
        {key, skills |> Map.values() |> Enum.sum_by(& &1[key]) |> round_lp(key)}
      end

    Map.put(totals, "skills", skills)
  end

  defp add_roll(acc, %{"skill" => skill, "lp_awarded" => lp})
       when is_binary(skill) and is_number(lp) do
    acc
    |> bump({skill, "rolls"}, 1)
    |> bump({skill, "lp_gained"}, lp)
  end

  defp add_roll(acc, _res), do: acc

  defp add_improvements(acc, res) do
    res
    |> Map.get("improvements", [])
    |> List.wrap()
    |> Enum.reduce(acc, fn
      %{"skill" => skill} = entry, acc when is_binary(skill) ->
        acc
        |> bump({skill, "attempts"}, 1)
        |> bump({skill, "improvements"}, if(entry["improved"] == true, do: 1, else: 0))

      _entry, acc ->
        acc
    end)
  end

  # Adds `by` to `key` of `skill` in the totals.
  defp bump(acc, {skill, key}, by) do
    Map.update(acc, skill, Map.put(empty(), key, by), fn s ->
      Map.update!(s, key, &round_lp(&1 + by, key))
    end)
  end

  defp empty, do: %{"rolls" => 0, "lp_gained" => 0.0, "attempts" => 0, "improvements" => 0}

  defp round_lp(value, "lp_gained"), do: Float.round(value * 1.0, 1)
  defp round_lp(value, _key), do: value
end

defmodule TalesForge.Ops.Playtest.PersonaCharacters do
  @moduledoc """
  The character each playtest persona creates and plays, instead of the pack's
  default character (Elara).

  The picks (name, race, class, past occupation, base stats, race bonus, skill
  levels and a one-line concept)
  are data in `priv/playtest/characters.json`, derived from the persona notes.
  The reasoning is in `docs/playtest-persona-characters.md` in `docs/`.
  They are built through `TalesForge.Characters.Creation`, the same functions the
  creation screen uses, with a fixed seed per persona, so every run of a persona
  plays the same character (same derived OCEAN, Maslow level, concerns and coins).
  """

  alias TalesForge.Characters.Creation

  @typedoc "One persona's pick, as in `characters.json`."
  @type pick :: %{required(String.t()) => term()}

  @doc "Every persona's pick, keyed by persona id."
  @spec picks() :: %{optional(String.t()) => pick()}
  def picks do
    Application.app_dir(:ex_tales_forge, "priv/playtest/characters.json")
    |> File.read!()
    |> Jason.decode!()
    |> Map.reject(fn {id, _} -> String.starts_with?(id, "_") end)
  end

  @doc "The pick for `persona_id`, or `nil` if it has none."
  @spec pick(String.t()) :: pick() | nil
  def pick(persona_id), do: Map.get(picks(), persona_id)

  @doc """
  Creates `persona_id`'s character for `adventure_id` with
  `TalesForge.Characters.Creation` and returns it in the shape of a pack
  character file, ready for `TalesForge.Game.create_session/1`.

  `{:error, :no_pick}` if the persona has no pick; a pick the creation rules
  reject returns their error.
  """
  @spec build(String.t(), String.t()) ::
          {:ok, map()}
          | {:error, :no_pick | Creation.error() | [Creation.error()]}
  def build(persona_id, adventure_id) do
    case pick(persona_id) do
      nil -> {:error, :no_pick}
      pick -> create(pick, persona_id, adventure_id)
    end
  end

  @doc """
  What the persona knows about the character it made, for its system prompt:
  name, race, class, past occupation and concept.

      iex> TalesForge.Ops.Playtest.PersonaCharacters.describe(%{"name" => "Ann", "race" => "half_elf", "class" => "priest", "concept" => "A healer."})
      "You created this character yourself: Ann, a half-elf priest. A healer."
      iex> TalesForge.Ops.Playtest.PersonaCharacters.describe(%{"name" => "Bo", "race" => "dwarf", "class" => "herbalist", "occupation" => "miner"})
      "You created this character yourself: Bo, a dwarf herbalist, a former miner."
  """
  @spec describe(pick()) :: String.t()
  def describe(%{"name" => name, "race" => race, "class" => class} = pick) do
    race = String.replace(race, "_", "-")
    article = if String.first(race) in ~w(a e i o u), do: "an", else: "a"

    [
      "You created this character yourself: #{name}, #{article} #{race} #{class}" <>
        if(pick["occupation"], do: ", a former #{pick["occupation"]}.", else: "."),
      pick["concept"]
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" ")
  end

  defp create(pick, persona_id, adventure_id) do
    draft = Creation.new(adventure_id, seed_key: "playtest-" <> persona_id)

    with {:ok, draft} <- Creation.choose_race(draft, pick["race"]),
         {:ok, draft} <- Creation.choose_class(draft, pick["class"]),
         {:ok, draft} <- occupation(draft, pick["occupation"]),
         {:ok, draft} <- set_stats(draft, pick["base_stats"]),
         {:ok, draft} <- race_bonus(draft, pick["race_bonus"]),
         {:ok, draft} <- skills(draft, pick["skills"]),
         {:ok, draft} <- Creation.set_name(draft, pick["name"]) do
      Creation.finalize(draft)
    end
  end

  defp set_stats(draft, stats) do
    Enum.reduce_while(stats, {:ok, draft}, fn {stat, value}, {:ok, draft} ->
      case Creation.set_stat(draft, stat, value) do
        {:ok, draft} -> {:cont, {:ok, draft}}
        error -> {:halt, error}
      end
    end)
  end

  defp occupation(draft, nil), do: {:ok, draft}
  defp occupation(draft, occupation), do: Creation.choose_occupation(draft, occupation)

  # Without skills the suggested spread for the final stats is used.
  defp skills(draft, nil), do: {:ok, Creation.suggest_skills(draft)}
  defp skills(draft, levels), do: Creation.set_skills(draft, levels)

  defp race_bonus(draft, nil), do: {:ok, draft}
  defp race_bonus(draft, picks), do: Creation.pick_race_bonus(draft, picks)
end

defmodule TalesForge.Ops.Playtest.PlayerView do
  @moduledoc """
  The persona bot's turn prompt, built only from what the play page shows: the
  transcript, header, NPC panel, character panel and clarification card. Never
  session events, GM reasoning or roll details.

  The GM always opens: the prompt starts with the opening scene narration (kept
  on every turn, even once the transcript window has moved past it), and the
  persona responds to it rather than making the first move.
  """

  alias TalesForge.Game
  alias TalesForge.Repo

  @transcript_entries 12

  @doc """
  The persona's prompt for turn `turn` of `turn_limit` in the session, with
  the open clarification card if there is one.
  """
  def render(session_id, clarification, {turn, turn_limit}) do
    session = session_id |> Game.get_session!() |> Repo.preload([:turns, :scenes])
    world = session.world_state || %{}
    character = Map.get(world, "character", %{})
    opening = TalesForge.World.opening_scene(session.id)

    [
      opening(opening),
      "Turn #{turn} of #{turn_limit}.",
      "Where: #{Map.get(world, "location_name", "Unknown")} · Time: #{Map.get(world, "world_clock", "—")}",
      "Character: #{Map.get(character, "name", "—")} · #{Game.quick_stats(character)}",
      "Inventory: #{inventory(character)}",
      "Here: #{npcs(world, session.id)}",
      "Story since the opening (latest last):\n" <> transcript(session, opening),
      question(clarification)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n\n")
  end

  defp opening(nil), do: nil
  defp opening(scene), do: "The Game Master opens the scene:\n#{scene.narrative}"

  defp inventory(character) do
    case Map.get(character, "inventory", []) do
      [] -> "empty pack"
      items -> Enum.map_join(items, ", ", &item_label/1)
    end
  end

  defp item_label(item) do
    name = Map.get(item, "name", "item")
    quantity = Map.get(item, "quantity", 1)
    if quantity > 1, do: "#{name} ×#{quantity}", else: name
  end

  # The people here as the player character sees them: a stranger by appearance (#1023).
  defp npcs(world, session_id) do
    case Game.present_npcs(
           world,
           TalesForge.Characters.cast(session_id),
           Game.strangers(session_id)
         ) do
      [] -> "nobody"
      npcs -> Enum.map_join(npcs, ", ", &seen_npc/1)
    end
  end

  defp seen_npc(%{role: nil, name: name}), do: name
  defp seen_npc(npc), do: "#{npc.name} (#{npc.role})"

  defp transcript(session, opening) do
    opening_id = opening && Game.scene_entry(opening).id

    session
    |> Game.transcript()
    |> Enum.reject(&(&1.id == opening_id))
    |> Enum.take(-@transcript_entries)
    |> case do
      [] -> "(nothing yet: you are answering the opening)"
      entries -> Enum.map_join(entries, "\n\n", &"[#{label(&1.role)}] #{&1.text}")
    end
  end

  defp label("player"), do: "You"
  defp label("gm"), do: "GM"
  defp label("scene"), do: "Scene"

  defp question(nil), do: "What do you do next?"

  defp question(clarification) do
    options =
      Enum.map_join(clarification["options"] || [], "\n", fn option ->
        "- option_id \"#{option["id"]}\": #{option["label"]}" <>
          if(option["description"], do: " (#{option["description"]})", else: "")
      end)

    "The Game Master asks: #{clarification["question"]}\n#{options}"
  end
end
