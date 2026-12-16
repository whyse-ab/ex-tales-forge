defmodule TalesForgeWeb.PlayLiveSceneGoodsTest do
  @moduledoc """
  Issue #988: the character panel keeps the real coins and pack when the
  scene completes while the play page is open.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Game.Processor.Scene
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  # The panel's coin line and pack, as the player reads them.
  defp panel(html) do
    [_, coins] = Regex.run(~r/Coins<\/span>\s*([^<]*)/, html)
    items = Regex.scan(~r/travel cloak|hunting knife/, html) |> length()
    {String.trim(coins), html =~ "Empty pack", items}
  end

  defp scene_pending(session) do
    raw = Repo.get!(GameSession, session.id)
    world = Map.delete(raw.world_state, "last_scene_location")
    raw |> GameSession.changeset(%{world_state: world}) |> Repo.update!()
  end

  test "the character panel shows the real coins and pack after the scene completes", %{
    conn: conn
  } do
    {:ok, session} = Sessions.create_session(%{name: "Scene goods", adventure_id: "tin_valley"})

    {:ok, view, html} = live(conn, ~p"/play/#{session.id}")
    {coins, empty?, items} = panel(html)
    assert coins == "2g 10s 0c"
    refute empty?
    assert items > 0

    # The scene runs again while the page is open, as it does for the first
    # scene of a new tale or after travel.
    scene_pending(session)
    {:ok, _payload} = Scene.run(session.id)

    html = render(view)
    assert panel(html) == {coins, false, items}
  end
end
