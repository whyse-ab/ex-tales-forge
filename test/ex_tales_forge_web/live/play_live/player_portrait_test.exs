defmodule TalesForgeWeb.PlayLive.PlayerPortraitTest do
  # Issue #1264: the PlayLive Character tab shows the player character's portrait.
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Game.Sessions

  test "the Character tab shows Elara Hald's portrait", %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Elara portrait", adventure_id: "tin_valley"})

    assert session.world_state["character"]["id"] == "elara_hald"

    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    tab = view |> element("#play-sheet-panel-character") |> render()

    assert tab =~
             ~r/<img[^>]*src="\/images\/characters\/tin_valley\/elara_hald_portrait\.webp"[^>]*>/
  end

  test "the Character tab of a custom player character without a portrait has no broken image", %{
    conn: conn
  } do
    {:ok, draft} = CC.new("tin_valley", seed_key: "s1") |> CC.choose_class("thief")
    {:ok, draft} = CC.choose_race(draft, "halfling")
    {:ok, draft} = CC.set_name(draft, "Pip Thistledown")
    {:ok, character} = CC.finalize(draft)

    {:ok, session} =
      Sessions.create_session(%{
        name: "Custom character",
        adventure_id: "tin_valley",
        character: character
      })

    id = session.world_state["character"]["id"]
    assert id == "pc_pip_thistledown"
    assert TalesForge.Visuals.portrait_url("tin_valley", id) == nil

    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    tab = view |> element("#play-sheet-panel-character") |> render()

    assert tab =~ "Pip Thistledown"
    refute tab =~ "player-character-portrait"
    refute tab =~ ~r/<img[^>]*_portrait/
  end
end
