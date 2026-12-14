defmodule TalesForge.Ops.Maintenance do
  @moduledoc """
  Owns: The code heat map and its trace sessions.

  Does not belong here: Deploy lanes (use Ops.Deploy). Game rules (use Turn). Admin pages for sessions (use Ops.Admin).

  The public module of the Maintenance sub-area of Ops (decision 0012). Other
  areas call this module, not the Maintenance internals. Each function
  delegates at run time to the internal module that does the work. The
  Maintenance sub-area holds the code heat map.

  Types: the data that callers get back or pattern-match on.

    * `t:TalesForge.Ops.Maintenance.CodeHeat.tile/0`: one tile of the heat map
      (`code_heat_tiles/2`).
    * `t:TalesForge.Ops.Maintenance.CodeHeat.Tracer.session/0`: a trace session
      (`start_trace/1`).
  """

  alias TalesForge.Ops.Maintenance.CodeHeat
  alias TalesForge.Ops.Maintenance.CodeHeat.{Sampler, Tracer}

  # Code heat map

  @doc """
  The child spec of the Maintenance sub-area: the hourly code heat sampler
  (`TalesForge.Ops.Maintenance.CodeHeat.Sampler.child_spec/1`). The application
  lists `TalesForge.Ops.Maintenance` as a child.
  """
  @spec child_spec(term()) :: Supervisor.child_spec()
  defdelegate child_spec(arg), to: Sampler

  @doc "One code heat setting (`TalesForge.Ops.Maintenance.CodeHeat.config/1`)."
  @spec code_heat_config(atom()) :: term()
  defdelegate code_heat_config(key), to: CodeHeat, as: :config

  @doc "The modules the tracer counts (`TalesForge.Ops.Maintenance.CodeHeat.traced_modules/0`)."
  @spec traced_modules() :: [module()]
  defdelegate traced_modules, to: CodeHeat

  @doc "The samples of the last `hours`, merged (`TalesForge.Ops.Maintenance.CodeHeat.window/1`)."
  @spec code_heat_window(pos_integer()) :: CodeHeat.merged()
  defdelegate code_heat_window(hours), to: CodeHeat, as: :window

  @doc "The AI calls since `since` (`TalesForge.Ops.Maintenance.CodeHeat.ai_calls/1`)."
  @spec code_heat_ai_calls(DateTime.t()) :: [CodeHeat.ai_line()]
  defdelegate code_heat_ai_calls(since), to: CodeHeat, as: :ai_calls

  @doc "The heat map tiles of sample rows (`TalesForge.Ops.Maintenance.CodeHeat.tiles/2`)."
  @spec code_heat_tiles([map()], keyword()) :: [CodeHeat.tile()]
  defdelegate code_heat_tiles(rows, opts), to: CodeHeat, as: :tiles

  @doc "Starts a trace of `modules` (`TalesForge.Ops.Maintenance.CodeHeat.Tracer.start/1`)."
  @spec start_trace([module()]) :: {:ok, Tracer.session()}
  defdelegate start_trace(modules), to: Tracer, as: :start

  @doc "The call counts of a trace (`TalesForge.Ops.Maintenance.CodeHeat.Tracer.read/2`)."
  @spec read_trace(Tracer.session(), [module()]) :: [Tracer.row()]
  defdelegate read_trace(session, modules), to: Tracer, as: :read

  @doc "Stops a trace (`TalesForge.Ops.Maintenance.CodeHeat.Tracer.stop/1`)."
  @spec stop_trace(Tracer.session()) :: :ok
  defdelegate stop_trace(session), to: Tracer, as: :stop
end
