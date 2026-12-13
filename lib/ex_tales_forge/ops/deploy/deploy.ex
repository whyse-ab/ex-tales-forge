defmodule TalesForge.Ops.Deploy do
  @moduledoc """
  Owns: The deploy lanes and the checks of deploy tooling.

  Does not belong here: Game code (use the game area). The code heat map (use Ops.Maintenance). Fly secrets and scale (they are Fly writes, see `CONTRIBUTING.md`).

  The public module of the Deploy sub-area of Ops (decision 0012). Other
  areas call this module, not the Deploy internals. Each function delegates
  at run time to the internal module that does the work. The functions are
  grouped by what callers need: the deploy lanes.

  Types: the data that callers get back or pattern-match on.

    * `t:TalesForge.Ops.Deploy.Lanes.t/0`: the lane lists of
      `.github/deploy-lanes.txt` (`lanes/1`).
  """

  alias TalesForge.Ops.Deploy.Lanes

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
end
