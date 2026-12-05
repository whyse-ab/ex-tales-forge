defmodule TalesForge.PlayerAuth do
  @moduledoc """
  Who plays: one `TalesForge.Tales.Viewer` from the session, rechecked on
  every request and LiveView mount. In this order:

    * a GitHub team member (`TalesForge.AdminAuth`): sees every tale;
    * an admitted X player (`TalesForge.Players`, session key `player_id`);
    * a reviewer with the access code (`TalesForge.ReviewerAuth`, session
      key `reviewer`) while that login is on.

  The session holds no token. A waitlisted or revoked player is no viewer.
  """

  alias TalesForge.AdminAuth
  alias TalesForge.Players
  alias TalesForge.Players.Player
  alias TalesForge.ReviewerAuth
  alias TalesForge.Tales.Viewer

  @player_key "player_id"
  @reviewer_key "reviewer"

  @doc "Session key holding the X player's id."
  @spec player_key() :: String.t()
  def player_key, do: @player_key

  @doc "Starts a session for an X player (admitted or waitlisted). Other identities are dropped."
  @spec put_player(Plug.Conn.t(), Player.t()) :: Plug.Conn.t()
  def put_player(conn, %Player{id: id}) do
    conn
    |> clear_session()
    |> Plug.Conn.configure_session(renew: true)
    |> Plug.Conn.put_session(@player_key, id)
  end

  @doc "Starts a reviewer session. Other identities are dropped."
  @spec put_reviewer(Plug.Conn.t()) :: Plug.Conn.t()
  def put_reviewer(conn) do
    conn
    |> clear_session()
    |> Plug.Conn.configure_session(renew: true)
    |> Plug.Conn.put_session(@reviewer_key, true)
  end

  @doc "Signs out: drops every identity key (GitHub, X player, reviewer)."
  @spec clear_session(Plug.Conn.t()) :: Plug.Conn.t()
  def clear_session(conn) do
    conn
    |> AdminAuth.clear_session()
    |> Plug.Conn.delete_session(@player_key)
    |> Plug.Conn.delete_session(@reviewer_key)
  end

  @doc """
  The viewer of a conn or a session map, or nil.

      iex> TalesForge.PlayerAuth.viewer(%{})
      nil
  """
  @spec viewer(Plug.Conn.t() | map()) :: Viewer.t() | nil
  def viewer(%Plug.Conn{} = conn), do: viewer(Plug.Conn.get_session(conn))

  def viewer(session) when is_map(session),
    do: team_viewer(session) || player_viewer(session) || reviewer_viewer(session)

  defp team_viewer(session) do
    if email = AdminAuth.current_email(session) do
      name = session[AdminAuth.github_login_key()] || email
      %Viewer{owner: name, team?: true, label: name}
    end
  end

  defp player_viewer(%{@player_key => id}) do
    case Players.get_admitted(id) do
      %Player{} = player ->
        %Viewer{owner: player.id, team?: false, label: "@#{player.x_username}"}

      nil ->
        nil
    end
  end

  defp player_viewer(_session), do: nil

  defp reviewer_viewer(%{@reviewer_key => true}) do
    if ReviewerAuth.enabled?(), do: %Viewer{owner: "reviewer", team?: false, label: "Reviewer"}
  end

  defp reviewer_viewer(_session), do: nil
end
