defmodule TalesForgeWeb.PlayBookmarksTest do
  @moduledoc """
  Bookmarks on the play page (Living Manuscript slice 6). The skin is on for
  everyone: the mark toggles, the Bookmarks tab lists the passages and the jump
  brings an entry into view.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Bookmarks
  alias TalesForge.Characters.Bookmarks.Bookmark
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  setup do
    {:ok, session} =
      Sessions.create_session(%{name: "Marked Valley", adventure_id: "tin_valley"})

    {:ok, _scene} = Sessions.ensure_scene(session)
    turns = for n <- 1..2, do: turn(session, n, "The door #{n} opens onto a long hall.")
    {:ok, session: session, turns: turns, cid: Bookmarks.character_id(session.id)}
  end

  defp turn(session, n, narrative) do
    %Turn{}
    |> Turn.changeset(%{
      game_session_id: session.id,
      turn_number: n,
      player_action: "I try door #{n}",
      narrative: narrative
    })
    |> Repo.insert!()
  end

  defp open(conn, session, login \\ "fpahlen") do
    conn |> log_in_admin("#{login}@example.com", login: login) |> live(~p"/play/#{session.id}")
  end

  describe "skin on" do
    test "each GM passage has a mark; player lines and the scene have none", %{
      conn: conn,
      session: session,
      turns: [t1, t2]
    } do
      {:ok, view, html} = open(conn, session)

      for page <- [html, render(view)] do
        assert length(Regex.scan(~r/data-ms-bookmark(?!-)/, page)) == 2
        assert page =~ ~s(phx-value-turn_id="#{t1.id}")
        assert page =~ ~s(phx-value-turn_id="#{t2.id}")
        assert page =~ ~s(aria-pressed="false")
      end

      assert has_element?(view, "#entries-#{t1.id}-gm button[data-ms-bookmark]")
      refute has_element?(view, "#entries-#{t1.id}-player button")
    end

    test "the Bookmarks tab is third and says it is empty", %{conn: conn, session: session} do
      {:ok, view, _html} = open(conn, session)

      tabs =
        ~r/data-tab="(\w+)"/ |> Regex.scan(render(view)) |> Enum.map(&List.last/1) |> Enum.uniq()

      assert tabs == ["scene", "character", "bookmarks", "map"]

      assert has_element?(
               view,
               "#bookmarks-empty",
               "Passages you mark in the story will appear here."
             )
    end

    test "marking flips the button and lists the passage; marking again removes it", %{
      conn: conn,
      session: session,
      turns: [t1, _t2]
    } do
      {:ok, view, _html} = open(conn, session)

      view |> element("#entries-#{t1.id}-gm button[data-ms-bookmark]") |> render_click()

      assert has_element?(
               view,
               ~s(#entries-#{t1.id}-gm button[aria-pressed="true"]),
               "Bookmarked"
             )

      assert has_element?(view, "#bookmarks-list", "Turn 1")
      assert has_element?(view, "#bookmarks-list", "The door 1 opens onto a long hall.")
      refute has_element?(view, "#bookmarks-empty")

      view |> element("#entries-#{t1.id}-gm button[data-ms-bookmark]") |> render_click()

      assert has_element?(view, ~s(#entries-#{t1.id}-gm button[aria-pressed="false"]))
      assert has_element?(view, "#bookmarks-empty")
      assert Repo.aggregate(Bookmark, :count) == 0
    end

    test "a reload shows the mark and the list again", %{
      conn: conn,
      session: session,
      turns: [_t1, t2]
    } do
      {:ok, view, _html} = open(conn, session)
      view |> element("#entries-#{t2.id}-gm button[data-ms-bookmark]") |> render_click()

      {:ok, again, html} = open(conn, session)

      for page <- [html, render(again)] do
        assert page =~ ~s(aria-pressed="true")
        assert page =~ "Turn 2"
      end
    end

    test "the list shows what the turn says now; the table holds no text", %{
      conn: conn,
      session: session,
      turns: [t1, _t2],
      cid: cid
    } do
      {:ok, :added, _} = Bookmarks.toggle(cid, t1.id)
      t1 |> Ecto.Changeset.change(narrative: "The hall is empty now.") |> Repo.update!()

      {:ok, view, _html} = open(conn, session)
      assert has_element?(view, "#bookmarks-list", "The hall is empty now.")
    end

    test "events with a turn that is not this session's, or no id, change nothing", %{
      conn: conn,
      session: session
    } do
      {:ok, other} = Sessions.create_session(%{name: "Other", adventure_id: "tin_valley"})
      foreign = turn(other, 1, "Somebody else's passage.")
      {:ok, view, _html} = open(conn, session)

      for id <- [foreign.id, Ecto.UUID.generate(), "nope", 7, nil] do
        render_hook(view, "toggle_bookmark", %{"turn_id" => id})
        render_hook(view, "jump_bookmark", %{"turn_id" => id})
      end

      assert Repo.aggregate(Bookmark, :count) == 0
      refute render(view) =~ "Somebody else"
    end

    test "jump sends the client to the entry that is on the page", %{
      conn: conn,
      session: session,
      turns: [t1, _t2],
      cid: cid
    } do
      {:ok, :added, _} = Bookmarks.toggle(cid, t1.id)
      {:ok, view, _html} = open(conn, session)

      view |> element("#bookmarks-list button[data-ms-bookmark-jump]") |> render_click()

      assert_push_event(view, "ms:jump", %{id: id})
      assert id == "entries-#{t1.id}-gm"
      assert has_element?(view, "##{id}")
    end

    test "jump brings in a marked turn the page has not loaded", %{
      conn: conn,
      session: session,
      cid: cid
    } do
      {:ok, view, _html} = open(conn, session)
      later = turn(session, 3, "A passage written after the page opened.")
      {:ok, :added, _} = Bookmarks.toggle(cid, later.id)
      refute has_element?(view, "#entries-#{later.id}-gm")

      render_hook(view, "jump_bookmark", %{"turn_id" => later.id})

      assert has_element?(
               view,
               "#entries-#{later.id}-gm",
               "A passage written after the page opened."
             )

      assert_push_event(view, "ms:jump", %{id: id})
      assert id == "entries-#{later.id}-gm"
    end

    test "jump refuses a passage that is not marked", %{
      conn: conn,
      session: session,
      turns: [t1, _t2]
    } do
      {:ok, view, _html} = open(conn, session)

      render_hook(view, "jump_bookmark", %{"turn_id" => t1.id})
      refute_push_event(view, "ms:jump", _)
    end
  end
end
