defmodule TalesForgeWeb.PlayLive.ChronicleBookmarkTest do
  # Issue #1095: a chronicle story passage with GM prose can be bookmarked like
  # a turn passage. Jev is the stub (TalesForge.Game.Chronicle.TalkStub), and
  # the LLM is the canned mock.
  use TalesForgeWeb.ConnCase, async: true

  import Ecto.Query
  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Bookmarks.Bookmark
  alias TalesForge.Game.Chronicle.Story
  alias TalesForge.Game.Chronicle.TalkStub
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Schemas.{SessionEvent, Turn}
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @look "Lanterns sway over the worn oak bar."

  setup %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Chronicle Bookmarks", adventure_id: "tin_valley"})

    TalesForge.DataCase.clear_chronicle!(session.id)

    on_exit(fn ->
      if pid = Instance.whereis(session.id), do: GenServer.stop(pid)
    end)

    TalkStub.put(:reads, %{"look" => "/look"})
    TalkStub.put(:lines, [@look])

    %{conn: log_in_admin(conn), session: session}
  end

  defp send_text(view, text) do
    view |> form("#action-form", %{message: text}) |> render_submit()
    await_idle(view)
    render(view)
  end

  defp await_idle(view, tries \\ 100) do
    cond do
      not has_element?(view, "input[name=message][disabled]") -> :ok
      tries == 0 -> flunk("the submit did not finish")
      true -> Process.sleep(50) && await_idle(view, tries - 1)
    end
  end

  # Plays one turn, then opens the page again so the input is free.
  defp play(conn, session) do
    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")
    view |> form("#action-form", %{message: "I look around the inn."}) |> render_submit()
    assert Repo.exists?(from t in Turn, where: t.game_session_id == ^session.id)
    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")
    view
  end

  defp chronicle_gm(session_id) do
    Repo.one!(
      from e in SessionEvent,
        where: e.game_session_id == ^session_id and e.kind == ^Story.kind(),
        order_by: [desc: e.inserted_at],
        limit: 1
    )
  end

  defp turn(session_id) do
    Repo.one!(
      from t in Turn,
        where: t.game_session_id == ^session_id,
        order_by: [asc: t.turn_number],
        limit: 1
    )
  end

  test "a chronicle passage can be marked and unmarked", %{conn: conn, session: session} do
    view = play(conn, session)
    send_text(view, "/look")
    event = chronicle_gm(session.id)
    gm = "#entries-chronicle-#{event.id}-gm"

    assert has_element?(view, gm, @look)
    view |> element("#{gm} button[data-ms-bookmark]") |> render_click()

    assert has_element?(view, ~s(#{gm} button[aria-pressed="true"]), "Bookmarked")
    assert has_element?(view, "#bookmarks-list", @look)

    view |> element("#{gm} button[data-ms-bookmark]") |> render_click()

    assert has_element?(view, ~s(#{gm} button[aria-pressed="false"]), "Bookmark")
    refute has_element?(view, "#bookmarks-list", @look)
    assert Repo.aggregate(Bookmark, :count) == 0
  end

  test "marks on a turn and a chronicle passage survive a reload, in story order", %{
    conn: conn,
    session: session
  } do
    view = play(conn, session)
    send_text(view, "/look")
    t = turn(session.id)
    event = chronicle_gm(session.id)

    view |> element("#entries-#{t.id}-gm button[data-ms-bookmark]") |> render_click()

    view
    |> element("#entries-chronicle-#{event.id}-gm button[data-ms-bookmark]")
    |> render_click()

    {:ok, again, _html} = live(conn, ~p"/play/#{session.id}")

    assert has_element?(again, ~s(#entries-#{t.id}-gm button[aria-pressed="true"]))
    assert has_element?(again, ~s(#entries-chronicle-#{event.id}-gm button[aria-pressed="true"]))

    ids =
      again
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#bookmarks-list button[data-ms-bookmark-jump]")
      |> Enum.map(fn el -> el |> LazyHTML.attribute("phx-value-turn_id") |> List.first() end)

    assert ids == [t.id, "chronicle-#{event.id}"]
  end

  test "the Bookmarks tab jumps to a marked chronicle passage", %{conn: conn, session: session} do
    view = play(conn, session)
    send_text(view, "/look")
    event = chronicle_gm(session.id)

    view
    |> element("#entries-chronicle-#{event.id}-gm button[data-ms-bookmark]")
    |> render_click()

    view
    |> element(~s(#bookmarks-list button[phx-value-turn_id="chronicle-#{event.id}"]))
    |> render_click()

    assert_push_event(view, "ms:jump", %{id: id})
    assert id == "entries-chronicle-#{event.id}-gm"
    assert has_element?(view, "##{id}")
  end

  test "player lines, the opening scene and an engine-only chronicle entry have no button", %{
    conn: conn,
    session: session
  } do
    view = play(conn, session)
    html = render(view)
    send_text(view, "/skills")

    page = render(view)
    doc = LazyHTML.from_fragment(page)

    for role <- ["player", "scene", "engine"] do
      buttons =
        doc
        |> LazyHTML.query(~s([data-ms-role="#{role}"] button[data-ms-bookmark]))
        |> Enum.count()

      assert buttons == 0, role
    end

    assert html =~ "data-ms-role"
    assert LazyHTML.query(doc, ~s([data-ms-role="engine"])) |> Enum.count() >= 1
    assert LazyHTML.query(doc, ~s([data-ms-role="scene"])) |> Enum.count() >= 1
  end

  test "a toggle for another game or an unknown id saves nothing and says so", %{
    conn: conn,
    session: session
  } do
    {:ok, other} = Sessions.create_session(%{name: "Other", adventure_id: "tin_valley"})
    {:ok, other_view, _} = live(conn, ~p"/play/#{other.id}")
    send_text(other_view, "/look")
    foreign = chronicle_gm(other.id)

    foreign_turn =
      %Turn{}
      |> Turn.changeset(%{
        game_session_id: other.id,
        turn_number: 1,
        player_action: "I wait",
        narrative: "Somebody else's passage."
      })
      |> Repo.insert!()

    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")

    for id <- [
          "chronicle-#{foreign.id}",
          foreign_turn.id,
          "chronicle-#{Ecto.UUID.generate()}",
          "nope"
        ] do
      html = render_hook(view, "toggle_bookmark", %{"turn_id" => id})
      assert html =~ "The bookmark was not saved."
    end

    assert Repo.aggregate(Bookmark, :count) == 0
  end
end
