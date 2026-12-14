defmodule TalesForge.Ops do
  @moduledoc """
  Owns: Tooling that is not the game: Playtest, Eval, Deploy, Admin and Maintenance.

  Does not belong here: Game rules or turn flow (use Game). AI calls and cost logs (use AI). Player sign-in (use Accounts). Pages and components (use Web).

  The one public module of the Ops area (decision 0012): the tooling that is
  not the game. Ops has five sub-areas, and each has its own public module:

    * `TalesForge.Ops.Playtest`: persona bot runs, their reports and the
      focus group.
    * `TalesForge.Ops.Eval`: the offline intent evaluation.
    * `TalesForge.Ops.Deploy`: the deploy lanes.
    * `TalesForge.Ops.Maintenance`: the code heat map.
    * `TalesForge.Ops.Admin`: the admin context for sessions and turns.

  Other areas call these modules, not the Ops internals. This module is the
  door for code that does not care which sub-area it talks to. It delegates
  at run time to the sub-area modules.
  """

  alias TalesForge.Ops.Playtest

  @doc "The git sha of the code that runs, or nil (`TalesForge.Ops.Playtest.git_sha/0`)."
  @spec git_sha() :: String.t() | nil
  defdelegate git_sha, to: Playtest
end
