defmodule TalesForge.Game.Chronicle.TalkStub do
  @moduledoc """
  Test adapter of `TalesForge.Game.Chronicle.Talk`. It makes no model call.

  Stub configuration is stored per calling process in ETS and looked up through
  `self()` and `:"$callers"` (so spawned `Task`, LiveView, and `Game.Instance`
  processes inherit the test's stub). Entries are removed automatically when
  the configuring process exits.

    * `read/3` sends `{:jev_read, text, menu}` to the configured `:pid` and
      replies the slot answers for `text` in the `:reads` map, or `:none`.
      Like Jev, it picks only a verb of `menu`. A mapped value is the slot
      answers, or a command line that the answers would build
      (`"/buy stew from brenna"`, `"/say to brenna"`), read here as the answers.
    * `speak/3` sends `{:llm_speak, system, user}` to that pid and replies
      the next line of the `:lines` list (the last line stays), or
      `"The stub narrates."`.
    * `introduced/3` sends `{:jev_names, text, names}` to that pid and
      replies the name for `text` in the `:names` map when it is one of
      `names`, or `:none`.
    * All send `{:talk_opts, opts}` too, so a test can check the session id
      that the model call carries.
  """

  @behaviour TalesForge.Game.Chronicle.Talk.Adapter

  use GenServer

  alias TalesForge.Game.Chronicle.Commands.Grammar

  @table __MODULE__
  @server __MODULE__

  @doc "Sets one or more stub options (`:pid`, `:reads`, `:lines`, `:names`, `:delay_ms`) for the calling process."
  @spec put(keyword()) :: :ok
  def put(opts) when is_list(opts) do
    ensure_started()
    GenServer.call(@server, {:put, self(), Map.new(opts)})
  end

  @doc "Sets one stub option for the calling process."
  @spec put(atom(), term()) :: :ok
  def put(key, value) when is_atom(key), do: put([{key, value}])

  @doc "Reads one stub option for the calling process or its `$callers`."
  @spec get(atom(), term()) :: term()
  def get(key, default \\ nil) when is_atom(key) do
    case lookup_key(key) do
      {:ok, _owner, value} -> value
      :error -> default
    end
  end

  @doc "Returns the configured stub delay in milliseconds for the calling process or its `$callers`."
  @spec delay_ms() :: non_neg_integer()
  def delay_ms, do: get(:delay_ms, 0)

  @impl GenServer
  def init(:ok) do
    :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
    {:ok, MapSet.new()}
  end

  @impl GenServer
  def handle_call({:put, pid, updates}, _from, monitored) do
    existing =
      case :ets.lookup(@table, pid) do
        [{^pid, config}] -> config
        [] -> %{}
      end

    :ets.insert(@table, {pid, Map.merge(existing, updates)})

    monitored =
      if MapSet.member?(monitored, pid) do
        monitored
      else
        Process.monitor(pid)
        MapSet.put(monitored, pid)
      end

    {:reply, :ok, monitored}
  end

  def handle_call({:pop_line, owner}, _from, monitored) do
    line =
      case :ets.lookup(@table, owner) do
        [{^owner, %{lines: [line | rest]} = config}] when rest != [] ->
          :ets.insert(@table, {owner, %{config | lines: rest}})
          line

        [{^owner, %{lines: [line]}}] ->
          line

        _other ->
          "The stub narrates."
      end

    {:reply, line, monitored}
  end

  @impl GenServer
  def handle_info({:DOWN, _ref, :process, pid, _reason}, monitored) do
    :ets.delete(@table, pid)
    {:noreply, MapSet.delete(monitored, pid)}
  end

  @impl TalesForge.Game.Chronicle.Talk.Adapter
  def read(text, menu, opts) do
    notify({:jev_read_started, text})
    Process.sleep(delay_ms())
    notify({:jev_read, text, menu})
    notify({:talk_opts, opts})

    case Map.fetch(get(:reads, %{}), text) do
      {:ok, answers} when is_map(answers) -> {:ok, answers}
      {:ok, line} -> answers(menu, line)
      :error -> :none
    end
  end

  # The slot answers that build `line`: the verb, and each argument as the
  # grammar reads it. `/say to brenna` answers the person brenna.
  defp answers(menu, line) do
    words = String.split(line)

    Enum.find_value(menu.verbs, :none, fn grammar ->
      verb = String.split(grammar.verb)

      if Enum.take(words, length(verb)) == verb do
        {:ok, slots(grammar, Enum.drop(words, length(verb)))}
      end
    end)
  end

  defp slots(%{verb: "/say"} = grammar, ["to" | person]),
    do: %{verb: grammar.verb, person: Enum.join(person, " ")}

  defp slots(%{verb: "/say"} = grammar, _words), do: %{verb: grammar.verb}

  defp slots(grammar, rest) do
    args =
      case Grammar.parse(grammar, String.split(grammar.verb) ++ rest) do
        {:ok, args} -> args
        _clarify -> %{}
      end

    Enum.reduce(grammar.args, %{verb: grammar.verb}, fn arg, answers ->
      case {Grammar.slot(arg.type), args[arg.name]} do
        {nil, _value} -> answers
        {_slot, nil} -> answers
        {slot, {n, item}} when is_integer(n) -> Map.put(answers, slot, item)
        {slot, {:all, item}} -> Map.put(answers, slot, item)
        {slot, {:coins, copper}} -> Map.put(answers, slot, "#{copper} copper")
        {slot, value} -> Map.put(answers, slot, value)
      end
    end)
  end

  @impl TalesForge.Game.Chronicle.Talk.Adapter
  def request(text, _opts) do
    case Map.fetch(get(:requests, %{}), text) do
      {:ok, request} -> {:ok, request}
      :error -> :none
    end
  end

  @impl TalesForge.Game.Chronicle.Talk.Adapter
  def introduced(text, names, opts) do
    notify({:jev_names, text, names})
    notify({:talk_opts, opts})
    name = Map.get(get(:names, %{}), text)
    if name in names, do: {:ok, name}, else: :none
  end

  @impl TalesForge.Game.Chronicle.Talk.Adapter
  def speak(system, user, opts) do
    notify({:llm_speak, system, user})
    notify({:talk_opts, opts})

    case lookup_key(:lines) do
      {:ok, owner, [_first, _second | _rest]} ->
        {:ok, GenServer.call(@server, {:pop_line, owner})}

      {:ok, _owner, [line]} ->
        {:ok, line}

      _none ->
        {:ok, "The stub narrates."}
    end
  end

  defp notify(message) do
    if pid = get(:pid), do: send(pid, message)
  end

  defp ensure_started do
    case GenServer.whereis(@server) do
      nil ->
        case GenServer.start(__MODULE__, :ok, name: @server) do
          {:ok, _pid} -> :ok
          {:error, {:already_started, _pid}} -> :ok
        end

      _pid ->
        :ok
    end
  end

  defp lookup_key(key) do
    case :ets.whereis(@table) do
      :undefined ->
        :error

      _ref ->
        Enum.find_value([self() | Process.get(:"$callers", [])], :error, fn pid ->
          case :ets.lookup(@table, pid) do
            [{^pid, %{^key => value}}] -> {:ok, pid, value}
            _other -> nil
          end
        end)
    end
  end
end
