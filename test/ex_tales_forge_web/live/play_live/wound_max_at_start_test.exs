defmodule TalesForgeWeb.PlayLive.WoundMaxAtStartTest do
  # Issue #1303: the player character's max wounds is the same on arrival and
  # after the first turn, for the pre-made and for a created character.
  # async: false - CreationGmStub keeps its script and pid in global state, which is not async-safe
  use TalesForgeWeb.ConnCase, async: false

  @async_timeout 5_000

  import Phoenix.LiveViewTest

  alias TalesForge.AdventureIds
  alias TalesForge.Game.Rules.Mechanics
  alias TalesForge.Game.Sessions

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp text(view, selector) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> LazyHTML.text()
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp status(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("dl div")
    |> Enum.find_value(fn div ->
      if div |> LazyHTML.text() |> String.contains?("Status"), do: LazyHTML.text(div)
    end)
    |> to_string()
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp assert_wounds(view, max) do
    assert status(view) =~ "0/#{max} wounds"
    assert text(view, "#play-sheet-panel-character") =~ ~r/Wounds\s*0\/#{max}(?!\d)/
  end

  # Submits one harmless turn; the stubbed turn runs inline in test.
  defp look_around(view) do
    view |> form("#action-form", %{message: "look around"}) |> render_submit()
    assert text(view, "[data-ms-role]") =~ "Turn 1"
  end

  test "the pre-made player character shows the rule's max wounds on arrival and after the first turn",
       %{conn: conn} do
    pc = AdventureIds.adventure().player_character
    max = Mechanics.wound_max(pc)

    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-play-as-prologue-button") |> render_click()
    {path, _flash} = await_play(view)
    "/play/" <> id = path

    {:ok, play, _html} = live(conn, path)
    assert_wounds(play, max)

    look_around(play)
    assert_wounds(play, max)
    assert Sessions.get_session!(id).world_state["character"]["wound_max"] == max
  end

  test "a created character with a max other than 3 shows the same max on arrival and after the first turn",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()

    for line <- [
          "A dwarf man, a warrior who was a miner.",
          "I am Senn, a hard hand off the west road."
        ] do
      view |> form("#creation-form", %{"line" => line}) |> render_submit()
      render_async(view, @async_timeout)
    end

    path = begin_the_tale(view)
    "/play/" <> id = path
    sheet = Sessions.get_session!(id).world_state["character"]
    max = Mechanics.wound_max(sheet)
    assert max != 3

    {:ok, play, _html} = live(conn, path)
    assert_wounds(play, max)

    look_around(play)
    assert_wounds(play, max)
  end
end
