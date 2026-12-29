defmodule TalesForge.Accounts do
  @moduledoc """
  Owns: Sign-in with GitHub, X and the reviewer code. Players, the waitlist and admission. The bearer token of the `/internal/*` endpoints.

  Does not belong here: Characters, also the character of a player (use Characters). Game sessions and turns (use Game). Pages, plugs and controllers (use Web). Which app this is, and other tooling (use Ops).

  The one public module of the Accounts area (decision 0012). The area has
  these parts:

    * `TalesForge.Accounts.PlayerAuth`: who plays, read from the session.
      Sign-in with X is in `TalesForge.Accounts.PlayerAuth.X`.
    * `TalesForge.Accounts.AdminAuth`: sign-in with GitHub for the team.
    * `TalesForge.Accounts.ReviewerAuth`: the reviewer access code.
    * `TalesForge.Accounts.Players`: players, the waitlist and the admit
      rules.
    * `TalesForge.Accounts.BearerToken`: the token of the machine-to-machine
      `/internal/*` endpoints.

  This module has no functions yet. Other areas still call the modules
  above. Each of these calls is in `.github/areas-allowlist.txt`. A later
  issue moves the calls to this module.
  """

  @doc false
  @spec player_name(term()) :: String.t()
  defdelegate player_name(owner), to: TalesForge.Accounts.Players

  @spec viewer(Plug.Conn.t() | map()) :: TalesForge.Game.Tales.Viewer.t() | nil
  defdelegate viewer(conn_or_session), to: TalesForge.Accounts.PlayerAuth

  @spec check_reviewer_code(term()) :: {:ok, String.t()} | :error
  defdelegate check_reviewer_code(code), to: TalesForge.Accounts.ReviewerAuth, as: :check_code
end
