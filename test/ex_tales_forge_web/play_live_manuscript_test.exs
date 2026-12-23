defmodule TalesForgeWeb.PlayLiveManuscriptTest do
  @moduledoc """
  The Living Manuscript skin is the play page: the shell carries the
  `ui-manuscript` class, the story has roles, the sheet and the portraits.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForgeWeb.Layouts

  @shell "play-shell flex h-dvh flex-col overflow-y-auto lg:overflow-hidden"

  setup do
    {:ok, session} =
      Sessions.create_session(%{name: "Manuscript Valley", adventure_id: "tin_valley"})

    {:ok, session: session}
  end

  defp play_html(conn, session, login) do
    {:ok, view, html} =
      conn |> log_in_admin("#{login}@example.com", login: login) |> live(~p"/play/#{session.id}")

    {html, render(view)}
  end

  describe "the skin" do
    test "a signed-in player on no list gets the skin", %{conn: conn, session: session} do
      {html, connected} = play_html(conn, session, "someone-else")

      for page <- [html, connected] do
        assert page =~ ~s(class="#{@shell} ui-manuscript")
        assert length(Regex.scan(~r/ui-manuscript/, page)) == 1
      end
    end

    test "the class sits on the shell and nowhere else", %{conn: conn, session: session} do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(class="#{@shell} ui-manuscript")
        assert length(Regex.scan(~r/ui-manuscript/, page)) == 1
      end
    end
  end

  describe "the story column" do
    setup %{session: session} do
      {:ok, _scene} = Sessions.ensure_scene(session)

      for n <- 1..2 do
        %Turn{}
        |> Turn.changeset(%{
          game_session_id: session.id,
          turn_number: n,
          player_action: "I try door #{n}",
          narrative: "The door #{n} opens."
        })
        |> Repo.insert!()
      end

      :ok
    end

    test "a scene, two player lines and two GM turns carry their role", %{
      conn: conn,
      session: session
    } do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        roles = ~r/data-ms-role="(\w+)"/ |> Regex.scan(page) |> Enum.map(&List.last/1)
        assert Enum.frequencies(roles) == %{"scene" => 1, "player" => 2, "gm" => 2}
      end
    end
  end

  describe "the viewport" do
    @viewport ~s(<meta name="viewport" content="width=device-width, initial-scale=1)

    test "the play page asks for viewport-fit=cover, once", %{conn: conn, session: session} do
      {html, _connected} = play_html(conn, session, "fpahlen")

      assert html =~ ~s(#{@viewport}, viewport-fit=cover")
      assert length(Regex.scan(~r/viewport-fit=cover/, html)) == 1
    end

    test "the home page asks for cover, once", %{conn: conn} do
      {:ok, _view, html} = conn |> log_in_admin("a@example.com", login: "fpahlen") |> live(~p"/")

      assert length(Regex.scan(~r/viewport-fit=cover/, html)) == 1
    end

    test "a page that is none of the manuscript pages never asks for cover", %{conn: conn} do
      {:ok, _view, html} =
        conn |> log_in_admin("a@example.com", login: "fpahlen") |> live(~p"/admin")

      refute html =~ "viewport-fit"
    end
  end

  describe "the input" do
    test "the input names the character and Act reads Write", %{
      conn: conn,
      session: session
    } do
      name = session.world_state["character"]["name"]

      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(placeholder="Speak as #{name}, or describe what you do…")
        assert page =~ ~r/>\s*Write\s*</
      end
    end
  end

  describe "the tabbed book page" do
    test "the right page has the tabs Scene, Character, Bookmarks and Map, and no Memories tab",
         %{
           conn: conn,
           session: session
         } do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(id="play-book")
        assert page =~ ~s(id="play-sheet")
        assert page =~ ~s(role="tablist")

        tabs =
          ~r/role="tab"[^>]*data-tab="(\w+)"/
          |> Regex.scan(page)
          |> Enum.map(&List.last/1)

        assert tabs == ["scene", "character", "bookmarks", "map"]

        labels =
          ~r/<button[^>]*role="tab"[^>]*>\s*(\w+)\s*<\/button>/
          |> Regex.scan(page)
          |> Enum.map(&List.last/1)

        assert labels == ["Scene", "Character", "Bookmarks", "Map"]
        refute page =~ "Memories"
        assert page =~ ~s(id="character-stats")
        assert page =~ "STR"
      end
    end

    test "Scene is open, and Character and Bookmarks are hidden until their tab opens", %{
      conn: conn,
      session: session
    } do
      {_html, page} = play_html(conn, session, "fpahlen")

      assert page =~ ~r/id="play-sheet-tab-scene"[^>]*aria-selected="true"/
      assert page =~ ~r/id="play-sheet-tab-character"[^>]*aria-selected="false"/
      refute page =~ ~r/id="play-sheet-panel-scene"[^>]*hidden/
      assert page =~ ~r/id="play-sheet-panel-character"[^>]*hidden/
      assert page =~ ~r/id="play-sheet-panel-bookmarks"[^>]*hidden/
    end

    test "the old stack of separate cards is gone", %{conn: conn, session: session} do
      {_html, page} = play_html(conn, session, "fpahlen")

      # The panels live only inside the one tabbed page.
      assert length(Regex.scan(~r/id="play-sheet"/, page)) == 1

      # The laptop CSS no longer shows every panel at once as a card stack,
      # and it no longer hides the tabs.
      css = File.read!("assets/css/manuscript.css")
      refute css =~ ~r/\[role="tabpanel"\]\[hidden\]\s*\{[^}]*display:\s*flex/
      refute css =~ ~r/#play-sheet-tabs\s*\{\s*display:\s*none/
      refute css =~ "play-sheet-panel-visuals"
    end
  end

  describe "the portraits" do
    test "every person present has a seal or an own-content image", %{
      conn: conn,
      session: session
    } do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        people =
          length(Regex.scan(~r/<li[^>]*>\s*(?:<button[^>]*>\s*)?<div[^>]*data-ms-avatar/, page))

        marks =
          length(Regex.scan(~r/data-ms-avatar[^>]*>\s*(<span[^>]*aria-hidden="true"|<img)/, page))

        assert people >= 1
        assert marks == people
      end
    end
  end

  describe "Layouts.play/1" do
    test "the shell always carries the ui-manuscript class" do
      assigns = %{}
      html = rendered_to_string(~H"<Layouts.play flash={%{}}>x</Layouts.play>")
      assert html =~ ~s(class="#{@shell} ui-manuscript")
      assert length(Regex.scan(~r/ui-manuscript/, html)) == 1
    end
  end
end
