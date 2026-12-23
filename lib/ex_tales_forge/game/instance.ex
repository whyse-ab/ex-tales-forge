defmodule TalesForge.Game.Instance.Request do
  @moduledoc """
  One turn for `TalesForge.Game.Instance.run_turn/2`: what
  `TalesForge.Game.Turn.run/3` takes, plus what the turn's Task
  inherits from the process that asked for it.

    * `session_id`, `raw_action`, `player_action` (the encoded
      `PlayerAction` map) and `opts`: the arguments of
      `TurnProcessor.run/3`.
    * `callers`: the asking process and its `$callers`, so the Task works on
      its behalf (Ecto sandbox and `Req.Test` ownership in tests, Logger
      metadata lineage).
    * `rand`: the asking process's `:rand` state (`:rand.export_seed/0`), so
      the dice roll as if the turn ran in that process; `run_turn/2` hands
      the state back afterwards. `:undefined` when it has none.
    * `logger`: the asking process's Logger metadata (the Oban job's).
  """

  require Logger

  @enforce_keys [:session_id, :raw_action, :player_action]
  defstruct [
    :session_id,
    :raw_action,
    :player_action,
    opts: [],
    callers: [],
    rand: :undefined,
    logger: []
  ]

  @type t :: %__MODULE__{
          session_id: Ecto.UUID.t(),
          raw_action: String.t(),
          player_action: map(),
          opts: keyword(),
          callers: [pid()],
          rand: term(),
          logger: keyword()
        }

  @doc """
  The request for a turn asked for by the calling process.

      iex> r = TalesForge.Game.Instance.Request.new("s1", {"I wait", %{}}, founder: "f")
      iex> {r.session_id, r.raw_action, r.opts, hd(r.callers) == self()}
      {"s1", "I wait", [founder: "f"], true}
  """
  @spec new(Ecto.UUID.t(), {String.t(), map()}, keyword()) :: t()
  def new(session_id, {raw_action, player_action}, opts \\ []) do
    %__MODULE__{
      session_id: session_id,
      raw_action: raw_action,
      player_action: player_action,
      opts: opts,
      callers: callers(),
      rand: :rand.export_seed(),
      logger: Logger.metadata()
    }
  end

  @doc "The calling process and its `$callers`."
  @spec callers() :: [pid()]
  def callers, do: [self() | Process.get(:"$callers", [])]
end

defmodule TalesForge.Game.Instance do
  @moduledoc """
  One process per active session (refactor step 10f, PR 1;
  `docs/design-gc-10f-one-process.md`). The session id is the world id
  until persistent worlds exist.

  It serializes the session's turns: `run_turn/2` queues a
  `TalesForge.Game.Instance.Request`, and the instance runs one request at a
  time, first in first out, each in a Task under
  `TalesForge.TaskSupervisor`, so its mailbox stays free while the GM
  call runs. The Task is linked to the instance: when the instance dies, the
  turn dies with it and its transaction rolls back, and the caller gets an
  error. The turn job does not retry it (`TalesForge.Workers.ProcessTurn`).

  The instance is started on the first `run_turn/2` under
  `TalesForge.World.Supervisor` (`restart: :temporary`: a crash does not restart it,
  so it cannot take the supervisor down; the next call starts it again), registered in
  `TalesForge.World.Registry` as `{:instance, session_id}`, and stops after
  15 minutes without work (`config :ex_tales_forge, :world_instance_idle_ms`).
  It is not started at boot.

  Once a turn has committed, the instance broadcasts the NPCs that spoke up
  in it (`:npc_initiatives` in the turn's payload,
  `TalesForge.Characters.broadcast_initiative/2`), after the turn's own
  `{:turn_completed, _}`.

  Its state is a cache, never the truth: the world tick and the session's
  GameCharacters, read from Postgres when it starts and after every turn.
  Nothing reads the cache yet.

  Decision 0025: the instance serializes the requests to the world's fact
  chronicle (`TalesForge.Game.Chronicle`): `chronicle/2` runs a command, a spend or a
  read on the chronicle as Postgres has it, one at a time. The turn writes its
  own chronicle facts (`TalesForge.Game.Chronicle.run/2`), so the instance keeps
  no copy of the chronicle that a turn could make stale.
  """

  use GenServer

  require Logger

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Instance.Request
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Turn
  alias TalesForge.Repo

  @idle_ms :timer.minutes(15)
  # Covers the GM call and its JSON retry.
  @call_timeout :timer.seconds(180)

  defstruct [
    :session_id,
    :world_tick,
    :running,
    :idle_timer,
    characters: [],
    queue: :queue.new()
  ]

  @type t :: %__MODULE__{}

  @doc false
  @spec child_spec(Ecto.UUID.t()) :: Supervisor.child_spec()
  def child_spec(session_id) do
    %{
      id: {__MODULE__, session_id},
      start: {__MODULE__, :start_link, [session_id, Request.callers()]},
      restart: :temporary
    }
  end

  # `callers`: the process that starts the instance (`child_spec/1` runs in it)
  # and its `$callers`, so the instance works on its behalf (Ecto sandbox in tests).
  @doc false
  @spec start_link(Ecto.UUID.t(), [pid()]) :: GenServer.on_start()
  def start_link(session_id, callers),
    do: GenServer.start_link(__MODULE__, {session_id, callers}, name: via(session_id))

  @doc "The instance's registered name."
  @spec via(Ecto.UUID.t()) :: {:via, Registry, {module(), {:instance, Ecto.UUID.t()}}}
  def via(session_id), do: {:via, Registry, {TalesForge.World.Registry, {:instance, session_id}}}

  @doc """
  Asks the session's chronicle (`TalesForge.Game.Chronicle.ask/3` lists the
  requests). Starts the instance when none runs.
  """
  @spec chronicle(Ecto.UUID.t(), term()) :: term()
  def chronicle(session_id, request),
    do: session_id |> ensure_started() |> GenServer.call({:chronicle, request})

  @doc "The running instance of the session, or nil."
  @spec whereis(Ecto.UUID.t()) :: pid() | nil
  def whereis(session_id) do
    case Registry.lookup(TalesForge.World.Registry, {:instance, session_id}) do
      [{pid, _}] -> pid
      [] -> nil
    end
  end

  @doc """
  Runs the turn after the session's turns queued before it, and returns what
  `Turn.run/3` returned; a turn that raised raises again here, with
  its stacktrace, as it did in the caller before. Starts the instance when
  none runs. An instance or Task that dies gives
  `{:error, {:turn_down, reason}}`.
  """
  @spec run_turn(Ecto.UUID.t(), Request.t()) :: {:ok, map()} | {:error, term()}
  def run_turn(session_id, %Request{session_id: session_id} = request) do
    session_id
    |> ensure_started()
    |> GenServer.call({:run_turn, request}, @call_timeout)
    |> played()
  catch
    :exit, reason -> {:error, {:turn_down, reason}}
  end

  defp played({:played, result, :undefined}), do: result

  defp played({:played, result, rand}) do
    :rand.seed(rand)
    result
  end

  defp played({:crashed, kind, reason, stacktrace}),
    do: :erlang.raise(kind, reason, stacktrace)

  defp played({:error, _} = error), do: error

  defp ensure_started(session_id) do
    case DynamicSupervisor.start_child(TalesForge.World.Supervisor, {__MODULE__, session_id}) do
      {:ok, pid} -> pid
      {:error, {:already_started, pid}} -> pid
    end
  end

  @impl true
  def init({session_id, callers}) do
    Process.put(:"$callers", callers)
    Process.flag(:trap_exit, true)
    {:ok, %__MODULE__{session_id: session_id}, {:continue, :load}}
  end

  @impl true
  def handle_continue(:load, state), do: {:noreply, state |> load() |> idle()}

  @impl true
  def handle_call({:chronicle, request}, _from, state),
    do: {:reply, Chronicle.run(state.session_id, request), state}

  def handle_call({:run_turn, %Request{} = request}, from, state) do
    state = %{state | queue: :queue.in({request, from}, state.queue)}
    {:noreply, state |> cancel_idle() |> next()}
  end

  @impl true
  def handle_info({ref, result}, %__MODULE__{running: {ref, from}} = state) do
    Process.demonitor(ref, [:flush])
    announce(state.session_id, result)
    GenServer.reply(from, result)
    {:noreply, %{state | running: nil} |> load() |> next()}
  end

  def handle_info({:DOWN, ref, :process, _pid, reason}, %__MODULE__{running: {ref, from}} = state) do
    Logger.warning("world turn down session=#{state.session_id} reason=#{inspect(reason)}")
    GenServer.reply(from, {:error, {:turn_down, reason}})
    {:noreply, %{state | running: nil} |> next()}
  end

  def handle_info({:EXIT, _pid, _reason}, state), do: {:noreply, state}

  def handle_info({:idle, ref}, %__MODULE__{running: nil, idle_timer: {ref, _timer}} = state) do
    if :queue.is_empty(state.queue), do: {:stop, :normal, state}, else: {:noreply, state}
  end

  def handle_info({:idle, _stale}, state), do: {:noreply, state}

  # Starts the next queued turn when none runs; idles when none is queued.
  defp next(%__MODULE__{running: nil} = state) do
    case :queue.out(state.queue) do
      {{:value, {request, from}}, queue} ->
        task = Task.Supervisor.async(TalesForge.TaskSupervisor, fn -> play(request) end)
        %{state | queue: queue, running: {task.ref, from}}

      {:empty, _queue} ->
        idle(state)
    end
  end

  defp next(state), do: state

  # The turn, as if it ran in the asking process (`Request`).
  defp play(%Request{} = request) do
    Process.put(:"$callers", request.callers)
    Logger.metadata(request.logger)
    if request.rand != :undefined, do: :rand.seed(request.rand)

    result =
      Turn.run(
        request.session_id,
        {request.raw_action, request.player_action},
        request.opts
      )

    {:played, result, :rand.export_seed()}
  catch
    kind, reason -> {:crashed, kind, reason, __STACKTRACE__}
  end

  # The NPCs that spoke up in a committed turn.
  defp announce(session_id, {:played, {:ok, %{npc_initiatives: initiatives}}, _rand}),
    do: Enum.each(initiatives, &Characters.broadcast_initiative(session_id, &1))

  defp announce(_session_id, _result), do: :ok

  defp load(%__MODULE__{session_id: session_id} = state) do
    case Repo.get(GameSession, session_id) do
      %GameSession{world_state: world} ->
        %{
          state
          | world_tick: world["world_tick"],
            characters: Characters.list(session_id, all: true)
        }

      nil ->
        state
    end
  end

  defp idle(state) do
    ref = make_ref()
    idle_ms = Application.get_env(:ex_tales_forge, :world_instance_idle_ms, @idle_ms)
    %{cancel_idle(state) | idle_timer: {ref, Process.send_after(self(), {:idle, ref}, idle_ms)}}
  end

  defp cancel_idle(%__MODULE__{idle_timer: nil} = state), do: state

  defp cancel_idle(%__MODULE__{idle_timer: {_ref, timer}} = state) do
    Process.cancel_timer(timer)
    %{state | idle_timer: nil}
  end
end
