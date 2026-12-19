defmodule TalesForgeWeb.PlayLive.MapTabTest do
  # Issue #1066: the Map tab draws the player character's grid and follows it.
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions

  setup %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Map Tin Valley", adventure_id: "tin_valley"})

    _ = Chronicle.run(session.id, :start)

    on_exit(fn ->
      case Instance.whereis(session.id) do
        nil -> :ok
        pid -> GenServer.stop(pid)
      end
    end)

    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    %{view: view}
  end

  defp you(view), do: view |> element("#play-map-you") |> render() |> cell()
  defp cell(html), do: html |> LazyHTML.from_fragment() |> LazyHTML.attribute("data-cell") |> hd()

  defp grid(view),
    do:
      view
      |> element("#play-map")
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.attribute("data-grid")
      |> hd()

  defp go(view, command), do: view |> form("#action-form", %{message: command}) |> render_submit()

  test "the Map tab renders the inn grid with 400 cells", %{view: view} do
    assert has_element?(view, "#play-sheet-tab-map", "Map")
    html = view |> element("#play-map") |> render()

    assert html |> LazyHTML.from_fragment() |> LazyHTML.query("[data-kind]") |> Enum.count() ==
             400

    assert grid(view) == "valley_inn"
  end

  test "/go east moves the marker and /go out shows the village grid", %{view: view} do
    # The door at [9, 0] has walls east and west, so step in first.
    go(view, "/go south")
    before = you(view)
    go(view, "/go east")
    refute you(view) == before

    go(view, "/go out")
    assert grid(view) == "tin_valley_village"
  end
end
