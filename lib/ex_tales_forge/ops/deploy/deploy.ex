defmodule TalesForge.Ops.Deploy do
  @moduledoc """
  The public module of the Deploy sub-area of Ops (decision 0012). Other
  areas call this module, not the Deploy internals. Each function delegates
  at run time to the internal module that does the work. The functions are
  grouped by what callers need: the deploy lanes and the code heat map.

  The `.github/scripts/*.exs` lane scripts do not use this module. They run
  under plain `elixir`, without deps, and load only the lane files they need;
  this file also names the code heat map, which needs Ecto.

  Types: the data that callers get back or pattern-match on.

    * `t:TalesForge.Ops.Deploy.Lanes.t/0`: the lane lists of
      `.github/deploy-lanes.txt` (`lanes/1`).
    * `t:TalesForge.Ops.Deploy.CodeHeat.tile/0`: one tile of the heat map
      (`code_heat_tiles/2`).
    * `t:TalesForge.Ops.Deploy.CodeHeat.Tracer.session/0`: a trace session
      (`start_trace/1`).
  """

  alias TalesForge.Ops.Deploy.{CodeHeat, Lanes}
  alias TalesForge.Ops.Deploy.CodeHeat.{Sampler, Tracer}

  # Deploy lanes

  @doc "The path of the lane lists (`TalesForge.Ops.Deploy.Lanes.default_path/0`)."
  @spec lanes_path() :: String.t()
  defdelegate lanes_path, to: Lanes, as: :default_path

  @doc "Reads the lane lists from the default path (`TalesForge.Ops.Deploy.Lanes.load/0`)."
  @spec lanes() :: Lanes.t()
  defdelegate lanes, to: Lanes, as: :load

  @doc "Reads the lane lists from `path` (`TalesForge.Ops.Deploy.Lanes.load/1`)."
  @spec lanes(Path.t()) :: Lanes.t()
  defdelegate lanes(path), to: Lanes, as: :load

  @doc "True when `path` is on the `[admin]` list (`TalesForge.Ops.Deploy.Lanes.admin?/2`)."
  @spec admin_file?(Lanes.t(), String.t()) :: boolean()
  defdelegate admin_file?(lanes, path), to: Lanes, as: :admin?

  @doc "The file edges of `mix xref graph --format dot` (`TalesForge.Ops.Deploy.Lanes.parse_xref_dot/1`)."
  @spec parse_xref_dot(String.t()) :: [Lanes.edge()]
  defdelegate parse_xref_dot(dot), to: Lanes

  @doc "The edges from game or shared code to admin code (`TalesForge.Ops.Deploy.Lanes.boundary_violations/2`)."
  @spec boundary_violations(Lanes.t(), [Lanes.edge()]) :: [
          %{kind: :game | :shared, from: String.t(), to: String.t()}
        ]
  defdelegate boundary_violations(lanes, edges), to: Lanes

  @doc "The patterns of one list that match no file (`TalesForge.Ops.Deploy.Lanes.unused_patterns/3`)."
  @spec unused_patterns(Lanes.t(), :admin | :game | :wiring | :founder, [String.t()]) ::
          [String.t()]
  defdelegate unused_patterns(lanes, key, files), to: Lanes

  # Code heat map

  @doc """
  The child spec of the Deploy sub-area: the hourly code heat sampler
  (`TalesForge.Ops.Deploy.CodeHeat.Sampler.child_spec/1`). The application
  lists `TalesForge.Ops.Deploy` as a child.
  """
  @spec child_spec(term()) :: Supervisor.child_spec()
  defdelegate child_spec(arg), to: Sampler

  @doc "One code heat setting (`TalesForge.Ops.Deploy.CodeHeat.config/1`)."
  @spec code_heat_config(atom()) :: term()
  defdelegate code_heat_config(key), to: CodeHeat, as: :config

  @doc "The modules the tracer counts (`TalesForge.Ops.Deploy.CodeHeat.traced_modules/0`)."
  @spec traced_modules() :: [module()]
  defdelegate traced_modules, to: CodeHeat

  @doc "The samples of the last `hours`, merged (`TalesForge.Ops.Deploy.CodeHeat.window/1`)."
  @spec code_heat_window(pos_integer()) :: CodeHeat.merged()
  defdelegate code_heat_window(hours), to: CodeHeat, as: :window

  @doc "The AI calls since `since` (`TalesForge.Ops.Deploy.CodeHeat.ai_calls/1`)."
  @spec code_heat_ai_calls(DateTime.t()) :: [CodeHeat.ai_line()]
  defdelegate code_heat_ai_calls(since), to: CodeHeat, as: :ai_calls

  @doc "The heat map tiles of sample rows (`TalesForge.Ops.Deploy.CodeHeat.tiles/2`)."
  @spec code_heat_tiles([map()], keyword()) :: [CodeHeat.tile()]
  defdelegate code_heat_tiles(rows, opts), to: CodeHeat, as: :tiles

  @doc "Starts a trace of `modules` (`TalesForge.Ops.Deploy.CodeHeat.Tracer.start/1`)."
  @spec start_trace([module()]) :: {:ok, Tracer.session()}
  defdelegate start_trace(modules), to: Tracer, as: :start

  @doc "The call counts of a trace (`TalesForge.Ops.Deploy.CodeHeat.Tracer.read/2`)."
  @spec read_trace(Tracer.session(), [module()]) :: [Tracer.row()]
  defdelegate read_trace(session, modules), to: Tracer, as: :read

  @doc "Stops a trace (`TalesForge.Ops.Deploy.CodeHeat.Tracer.stop/1`)."
  @spec stop_trace(Tracer.session()) :: :ok
  defdelegate stop_trace(session), to: Tracer, as: :stop
end
