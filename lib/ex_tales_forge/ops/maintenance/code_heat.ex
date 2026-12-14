defmodule TalesForge.Ops.Maintenance.CodeHeat do
  @moduledoc """
  The code heat map: call counts and call time of the app's functions, one
  sample each hour.

  `TalesForge.Ops.Maintenance.CodeHeat.Sampler` traces the app's modules with BEAM call-time
  tracing (`TalesForge.Ops.Maintenance.CodeHeat.Tracer`). Each hour it writes one sample with
  the counts of that hour (`TalesForge.Schemas.CodeHeatSnapshot`). It also
  writes one sample when it stops. The admin page `/admin/operate/code-heat`
  (`TalesForgeWeb.AdminLive.CodeHeatLive`) merges the samples of the last
  24 hours (`window/1`, `merge/3`) and shows them as a heat map of apps,
  modules or functions.

  The heat map always runs, on every app including production (`config/config.exs`
  sets `:enabled`; `config/test.exs` turns it off). `config(:enabled)` says whether it runs.

  Config `config :ex_tales_forge, TalesForge.Ops.Maintenance.CodeHeat`:

  - `:enabled`: true in `config/config.exs`, false in `config/test.exs`.
  - `:read_every_ms`: the sampler writes one sample and starts a new session
    at this interval. Default 1 hour.
  - `:max_modules`: the maximum number of traced modules. Default 1500.
  - `:max_rows`: the maximum number of functions in one sample (the
    functions with the most time). Default 2000.
  - `:keep`: the number of samples to keep. Default 72 (3 days of hourly samples).

  The page shows no money. AI calls (Jev and LLM) show the number of calls
  and the time only (`ai_calls/1`).
  """

  import Ecto.Query

  alias TalesForge.Game.Rules.Coerce
  alias TalesForge.Ops.Admin.AppRole
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall
  alias TalesForge.Schemas.CodeHeatSnapshot

  @app :ex_tales_forge

  @defaults [
    enabled: false,
    read_every_ms: :timer.hours(1),
    max_modules: 1500,
    max_rows: 2000,
    keep: 72
  ]

  # Modules whose functions make AI calls. The page marks them "AI".
  @ai_modules ~w(TalesForge.AI.Jev TalesForge.AI.Jev.Intent TalesForge.Characters.Reactions TalesForge.AI.LLM)

  # The number of tiles that can be a hot spot.
  @hot_count 5

  defmodule Sample do
    @moduledoc """
    The window of one sample: when it started and ended, and how many
    modules were traced.
    """
    defstruct [:started_at, :ended_at, modules: 0]

    @typedoc "The window of one sample."
    @type t :: %__MODULE__{
            started_at: DateTime.t(),
            ended_at: DateTime.t(),
            modules: non_neg_integer()
          }
  end

  @typedoc "The level of a tile: one app, one module or one function."
  @type level :: :app | :module | :function

  @typedoc "The value that sets the color: calls, total time or average time."
  @type metric :: :calls | :total | :avg

  @typedoc """
  One tile of the heat map. `heat` is from 0 to 1 (log scale of `value`).
  `hot` is true for a hot spot. `ai` is true for a module that makes AI calls.
  """
  @type tile :: %{
          key: String.t(),
          label: String.t(),
          app: String.t(),
          module: String.t() | nil,
          calls: non_neg_integer(),
          time_us: non_neg_integer(),
          avg_us: float(),
          value: number(),
          heat: float(),
          hot: boolean(),
          ai: boolean()
        }

  @typedoc "One line of the AI call summary: count and time, no money."
  @type ai_line :: %{
          call_type: String.t(),
          purpose: String.t(),
          calls: non_neg_integer(),
          total_ms: non_neg_integer(),
          avg_ms: float()
        }

  @doc "Returns the value of config key `key` (see the moduledoc)."
  @spec config(atom()) :: term()
  def config(key) do
    :ex_tales_forge
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(key, Keyword.fetch!(@defaults, key))
  end

  @doc """
  Returns the modules to trace: the app's own loaded modules, without the
  heat map's own modules and the Mix tasks, at most `:max_modules`.
  """
  @spec traced_modules() :: [module()]
  def traced_modules do
    (Application.spec(@app, :modules) || [])
    |> Enum.reject(&skip?/1)
    |> Enum.filter(&Code.ensure_loaded?/1)
    |> Enum.take(config(:max_modules))
  end

  defp skip?(module) do
    name = Atom.to_string(module)

    String.starts_with?(name, ["Elixir.TalesForge.Ops.Maintenance.CodeHeat", "Elixir.Mix.Tasks."])
  end

  @doc """
  Writes one sample for the window in `sample`. `totals` maps
  `{module, function, arity}` to `{calls, time_us}`. The sample keeps the `:max_rows` functions with the
  most time. Then the oldest samples above `:keep` are deleted.
  """
  @spec save(map(), Sample.t()) :: {:ok, CodeHeatSnapshot.t()} | {:error, Ecto.Changeset.t()}
  def save(totals, %Sample{} = sample) do
    rows =
      totals
      |> Enum.map(fn {{m, f, a}, {calls, time_us}} ->
        %{
          "app" => app_of(m),
          "module" => inspect(m),
          "function" => "#{f}/#{a}",
          "calls" => calls,
          "time_us" => time_us
        }
      end)
      |> Enum.sort_by(& &1["time_us"], :desc)
      |> Enum.take(config(:max_rows))

    result =
      %CodeHeatSnapshot{}
      |> CodeHeatSnapshot.changeset(%{
        app_name: AppRole.app_name(),
        started_at: sample.started_at,
        ended_at: sample.ended_at,
        modules: sample.modules,
        rows: rows
      })
      |> Repo.insert()

    with {:ok, _snapshot} <- result, do: prune()
    result
  end

  defp app_of(module) do
    case Application.get_application(module) do
      nil -> Atom.to_string(@app)
      app -> Atom.to_string(app)
    end
  end

  defp prune do
    keep =
      from(s in CodeHeatSnapshot,
        order_by: [desc: s.ended_at],
        limit: ^config(:keep),
        select: s.id
      )

    Repo.delete_all(from(s in CodeHeatSnapshot, where: s.id not in subquery(keep)))
  end

  @doc "Returns the newest sample, or nil when there is no sample."
  @spec latest() :: CodeHeatSnapshot.t() | nil
  def latest do
    Repo.one(from(s in CodeHeatSnapshot, order_by: [desc: s.ended_at], limit: 1))
  end

  @typedoc """
  The samples of a time window, merged: the first start, the last end, the
  number of samples, the most traced modules and the merged rows.
  """
  @type merged :: %{
          started_at: DateTime.t() | nil,
          ended_at: DateTime.t() | nil,
          samples: non_neg_integer(),
          modules: non_neg_integer(),
          rows: [map()]
        }

  @doc """
  Returns the samples that end in the last `hours` hours, merged with
  `merge/3`. The window rolls: it ends now.
  """
  @spec window(pos_integer()) :: merged()
  def window(hours \\ 24) do
    to = DateTime.utc_now()
    from = DateTime.add(to, -hours, :hour)

    samples =
      Repo.all(
        from(s in CodeHeatSnapshot,
          where: s.ended_at > ^from and s.ended_at <= ^to,
          order_by: [asc: s.ended_at]
        )
      )

    merge(samples, from, to)
  end

  @doc """
  Merges the samples that end after `from` and at or before `to` into one
  row list. Rows with the same app, module and function add their calls and
  time. The rows are sorted by time, the most first. This function is pure:
  pass its rows to `tiles/2`.

      iex> at = fn h -> DateTime.add(~U[2026-10-12 00:00:00Z], h, :hour) end
      iex> row = fn calls -> %{"app" => "a", "module" => "M", "function" => "f/1", "calls" => calls, "time_us" => calls} end
      iex> samples = [
      ...>   %{started_at: at.(0), ended_at: at.(1), modules: 2, rows: [row.(1)]},
      ...>   %{started_at: at.(1), ended_at: at.(2), modules: 3, rows: [row.(2)]},
      ...>   %{started_at: at.(30), ended_at: at.(31), modules: 3, rows: [row.(9)]}
      ...> ]
      iex> merged = TalesForge.Ops.Maintenance.CodeHeat.merge(samples, at.(0), at.(24))
      iex> {merged.samples, merged.modules, merged.rows}
      {2, 3, [%{"app" => "a", "module" => "M", "function" => "f/1", "calls" => 3, "time_us" => 3}]}
      iex> TalesForge.Ops.Maintenance.CodeHeat.merge([], at.(0), at.(24)).rows
      []
  """
  @spec merge([map()], DateTime.t(), DateTime.t()) :: merged()
  def merge(samples, from, to) do
    in_window =
      Enum.filter(samples, fn s ->
        DateTime.compare(s.ended_at, from) == :gt and DateTime.compare(s.ended_at, to) != :gt
      end)

    rows =
      in_window
      |> Enum.flat_map(& &1.rows)
      |> Enum.group_by(&{&1["app"], &1["module"], &1["function"]})
      |> Enum.map(fn {{app, module, function}, group} ->
        %{
          "app" => app,
          "module" => module,
          "function" => function,
          "calls" => group |> Enum.map(& &1["calls"]) |> Enum.sum(),
          "time_us" => group |> Enum.map(& &1["time_us"]) |> Enum.sum()
        }
      end)
      |> Enum.sort_by(&{&1["time_us"], &1["module"], &1["function"]}, :desc)

    %{
      started_at: in_window |> Enum.map(& &1.started_at) |> Enum.min(DateTime, fn -> nil end),
      ended_at: in_window |> Enum.map(& &1.ended_at) |> Enum.max(DateTime, fn -> nil end),
      samples: length(in_window),
      modules: in_window |> Enum.map(& &1.modules) |> Enum.max(fn -> 0 end),
      rows: rows
    }
  end

  @doc """
  Returns the tiles of `rows` (the rows of a sample). Options: `:level`
  (`t:level/0`, default `:module`), `:metric` (`t:metric/0`, the value that
  sets the color, default `:total`), `:module` (a part of the module name,
  any case) and `:min` (the minimum value of the metric). The tiles are sorted by value,
  the highest first. The #{@hot_count} highest tiles with a heat of 0.5 or
  more are hot spots.

      iex> rows = [
      ...>   %{"app" => "a", "module" => "M", "function" => "f/1", "calls" => 10, "time_us" => 50},
      ...>   %{"app" => "a", "module" => "N", "function" => "g/0", "calls" => 1, "time_us" => 5}
      ...> ]
      iex> TalesForge.Ops.Maintenance.CodeHeat.tiles(rows, level: :module, metric: :calls) |> Enum.map(&{&1.label, &1.value})
      [{"M", 10}, {"N", 1}]
      iex> TalesForge.Ops.Maintenance.CodeHeat.tiles(rows, level: :app, metric: :total) |> Enum.map(&{&1.label, &1.value})
      [{"a", 55}]
      iex> TalesForge.Ops.Maintenance.CodeHeat.tiles(rows, level: :function, metric: :calls, module: "n") |> Enum.map(& &1.label)
      ["N.g/0"]
  """
  @spec tiles([map()], keyword()) :: [tile()]
  def tiles(rows, opts \\ []) do
    level = Keyword.get(opts, :level, :module)
    metric = Keyword.get(opts, :metric, :total)
    filter = opts |> Keyword.get(:module, "") |> to_string() |> String.trim() |> String.downcase()
    min = Keyword.get(opts, :min, 0) || 0

    rows
    |> Enum.filter(&(filter == "" or String.contains?(String.downcase(&1["module"]), filter)))
    |> Enum.group_by(&group_key(&1, level))
    |> Enum.map(&tile(&1, level, metric))
    |> Enum.filter(&(&1.value >= min))
    |> Enum.sort_by(& &1.value, :desc)
    |> rank_heat()
  end

  # Tiles sorted by value, highest first: the heat, and the hot spots.
  defp rank_heat(tiles) do
    max = tiles |> Enum.map(& &1.value) |> Enum.max(fn -> 0 end)

    tiles
    |> Enum.with_index()
    |> Enum.map(fn {tile, rank} ->
      heat = heat(tile.value, max)
      %{tile | heat: heat, hot: rank < @hot_count and heat >= 0.5 and tile.value > 0}
    end)
  end

  defp group_key(row, :app), do: row["app"]
  defp group_key(row, :module), do: row["module"]
  defp group_key(row, :function), do: row["module"] <> "." <> row["function"]

  defp tile({key, [first | _] = group}, level, metric) do
    calls = group |> Enum.map(& &1["calls"]) |> Enum.sum()
    time_us = group |> Enum.map(& &1["time_us"]) |> Enum.sum()
    avg_us = if calls > 0, do: time_us / calls, else: 0.0
    module = if level == :app, do: nil, else: first["module"]

    tile = %{
      key: key,
      label: key,
      app: first["app"],
      module: module,
      calls: calls,
      time_us: time_us,
      avg_us: avg_us,
      heat: 0.0,
      hot: false,
      ai: module in @ai_modules
    }

    Map.put(tile, :value, value(metric, tile))
  end

  defp value(:calls, tile), do: tile.calls
  defp value(:total, tile), do: tile.time_us
  defp value(:avg, tile), do: Float.round(tile.avg_us, 1)

  @doc """
  Returns the heat of `value` from 0 to 1 on a log scale, where `max` is 1.

      iex> TalesForge.Ops.Maintenance.CodeHeat.heat(0, 100)
      0.0
      iex> TalesForge.Ops.Maintenance.CodeHeat.heat(100, 100)
      1.0
  """
  @spec heat(number(), number()) :: float()
  def heat(value, max) when max > 0 and value > 0,
    do: Float.round(:math.log(1 + value) / :math.log(1 + max), 3)

  def heat(_value, _max), do: 0.0

  @doc """
  Returns the AI calls (Jev and LLM) since `since`, grouped by call type and
  purpose: the number of calls and the time in milliseconds. It shows no
  money.
  """
  @spec ai_calls(DateTime.t()) :: [ai_line()]
  def ai_calls(since) do
    from(c in AICall,
      where: c.call_type in ["jev", "llm"] and c.inserted_at >= ^since,
      group_by: [c.call_type, c.purpose],
      select: %{
        call_type: c.call_type,
        purpose: c.purpose,
        calls: count(c.id),
        total_ms: coalesce(sum(c.latency_ms), 0)
      }
    )
    |> Repo.all()
    |> Enum.map(fn line ->
      total = Coerce.to_int(line.total_ms, 0)

      %{line | total_ms: total, purpose: line.purpose || "(none)"}
      |> Map.put(:avg_ms, Float.round(total / max(line.calls, 1), 1))
    end)
    |> Enum.sort_by(& &1.total_ms, :desc)
  end
end

defmodule TalesForge.Ops.Maintenance.CodeHeat.Sampler do
  @moduledoc """
  The hourly task of the code heat map (`TalesForge.Ops.Maintenance.CodeHeat`).

  When the heat map is on (`TalesForge.Ops.Maintenance.CodeHeat.config(:enabled)`), the sampler
  starts call-time tracing of the app's modules (`TalesForge.Ops.Maintenance.CodeHeat.Tracer`).
  At each `:read_every_ms` (1 hour) it reads the counters, writes one sample
  with the counts of that hour (`TalesForge.Ops.Maintenance.CodeHeat.save/2`) and starts a
  new trace session from zero. When the heat map is off, the sampler does
  not start.

  When the sampler stops (`terminate/2`, for example when Fly stops the
  machine with SIGTERM), it writes one sample with the counts since the last
  sample. Then it stops the trace session. The BEAM also removes the session
  when the sampler process stops.
  """
  use GenServer

  require Logger

  alias TalesForge.Ops.Maintenance.CodeHeat
  alias TalesForge.Ops.Maintenance.CodeHeat.Tracer

  @doc """
  Starts the sampler. Returns `:ignore` when the heat map is off on this app.
  Options: `:name` (default `#{inspect(__MODULE__)}`), `:modules` (default
  `TalesForge.Ops.Maintenance.CodeHeat.traced_modules/0`) and `:force` (start also when the
  heat map is off, for tests).
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    if Keyword.get(opts, :force, false) or CodeHeat.config(:enabled) do
      GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
    else
      :ignore
    end
  end

  @doc """
  Writes one sample now with the counts since the last sample and starts
  again from zero. Returns the result of `TalesForge.Ops.Maintenance.CodeHeat.save/2`.
  """
  @spec sample_now(GenServer.server()) :: {:ok, struct()} | {:error, Ecto.Changeset.t()}
  def sample_now(server \\ __MODULE__), do: GenServer.call(server, :sample, 30_000)

  @impl true
  def init(opts) do
    Process.flag(:trap_exit, true)
    modules = Keyword.get_lazy(opts, :modules, &CodeHeat.traced_modules/0)
    {:ok, session} = Tracer.start(modules)

    Logger.info("code_heat started modules=#{length(modules)}")
    schedule(:read, CodeHeat.config(:read_every_ms))

    {:ok, %{session: session, modules: modules, started_at: DateTime.utc_now()}}
  end

  @impl true
  def handle_info(:read, state) do
    schedule(:read, CodeHeat.config(:read_every_ms))
    {_result, state} = sample(state)
    {:noreply, state}
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl true
  def handle_call(:sample, _from, state) do
    {result, state} = sample(state)
    {:reply, result, state}
  end

  @impl true
  def terminate(_reason, state) do
    {_result, state} = sample(state, restart: false)
    Tracer.stop(state.session)
  end

  # Read the counters, write one sample of them, then start a new session
  # from zero (unless the sampler stops).
  defp sample(state, opts \\ []) do
    started = System.monotonic_time(:microsecond)
    rows = Tracer.read(state.session, state.modules)
    :ok = Tracer.stop(state.session)

    session =
      if Keyword.get(opts, :restart, true) do
        {:ok, session} = Tracer.start(state.modules)
        session
      else
        state.session
      end

    counts =
      Enum.reduce(rows, %{}, fn {m, f, a, calls, time_us}, acc ->
        Map.update(acc, {m, f, a}, {calls, time_us}, fn {c, t} -> {c + calls, t + time_us} end)
      end)

    now = DateTime.utc_now()

    result = CodeHeat.save(counts, sample_window(state, now))

    Logger.info(
      "code_heat sample functions=#{map_size(counts)} " <>
        "duration_ms=#{div(System.monotonic_time(:microsecond) - started, 1000)}"
    )

    {result, %{state | session: session, started_at: now}}
  end

  defp schedule(message, ms), do: Process.send_after(self(), message, ms)

  defp sample_window(state, now),
    do: %CodeHeat.Sample{
      started_at: state.started_at,
      ended_at: now,
      modules: length(state.modules)
    }
end

defmodule TalesForge.Ops.Maintenance.CodeHeat.Tracer do
  @moduledoc """
  Call-time tracing of the app's own modules with the BEAM's built-in tracer.

  The tracer uses one isolated trace session (`:trace.session_create/3`, OTP
  27). The session sets the `call` flag on all processes and a `call_time`
  pattern on each traced module. A `call_time` pattern sends no trace
  messages. The BEAM only counts the calls and the time in each function.
  Other tracers (for example the telemetry dashboard) keep their own sessions.

  The overhead is low and bounded:

  - Only the modules in the list get a pattern. Library and OTP code stays
    untraced.
  - The caller limits the list (`:max_modules` in `TalesForge.Ops.Maintenance.CodeHeat`).
  - `read/2` reads the counters. Then `stop/1` destroys the session and the
    BEAM removes all patterns and counters.

  Measured overhead (`mix code_heat.overhead`, OTP 27.3, 8 cores, 263 traced
  modules, 2026-10-10):

  - Each traced call takes 80 to 130 ns more.
  - A small function (0.33 µs) takes 0.43 to 0.47 µs. This is the worst case.
  - `TalesForgeWeb.AdminSections.breadcrumbs/2` (19 traced calls) takes
    1.8 µs untraced and 4.3 µs traced.
  - A request or a turn that makes 10,000 traced calls takes about 1.3 ms more.
    Database, LLM and Jev calls take most of the time of a turn.
  - Start of a session: 70 to 95 ms. Read of the counters: 12 to 13 ms. Stop:
    9 to 13 ms. The sampler does these once each hour.
  """

  @typedoc "A started trace session."
  @type session :: :trace.session()

  @typedoc "Counters of one function: `{module, function, arity, calls, time_us}`."
  @type row :: {module(), atom(), arity(), non_neg_integer(), non_neg_integer()}

  @doc """
  Starts a trace session and sets a `call_time` pattern on each module in
  `modules`. The tracer process is the caller. Returns `{:ok, session}`.
  """
  @spec start([module()]) :: {:ok, session()}
  def start(modules) when is_list(modules) do
    session = :trace.session_create(:code_heat, self(), [])
    _ = :trace.process(session, :all, true, [:call])

    Enum.each(modules, fn module ->
      _ = :trace.function(session, {module, :_, :_}, true, [:call_time])
    end)

    {:ok, session}
  end

  @doc """
  Reads the counters of each function in `modules`. Returns one row for
  each function with one or more calls. The counters of all processes
  are added together. The generated functions `module_info` and `__info__`
  are not in the result.
  """
  @spec read(session(), [module()]) :: [row()]
  def read(session, modules) do
    for module <- modules,
        {function, arity} <- functions(module),
        function not in [:module_info, :__info__],
        {calls, time_us} = counters(session, {module, function, arity}),
        calls > 0 do
      {module, function, arity, calls, time_us}
    end
  end

  @doc """
  Stops the session. The BEAM removes its patterns, flags and counters.
  Returns `:ok`, also for a session that is already stopped.
  """
  @spec stop(session()) :: :ok
  def stop(session) do
    _ = :trace.session_destroy(session)
    :ok
  end

  defp functions(module) do
    if function_exported?(module, :module_info, 1),
      do: module.module_info(:functions),
      else: []
  end

  defp counters(session, mfa) do
    case :trace.info(session, mfa, :call_time) do
      {:call_time, list} when is_list(list) ->
        Enum.reduce(list, {0, 0}, fn {_pid, count, s, us}, {calls, time} ->
          {calls + count, time + s * 1_000_000 + us}
        end)

      _ ->
        {0, 0}
    end
  end
end
