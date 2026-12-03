defmodule TalesForgeWeb.PlayLiveManuscriptTest do
  @moduledoc """
  The Living Manuscript skin is on for everyone (`TalesForge.UiManuscript`).
  The play page gains the `ui-manuscript` class; the env reads are gone.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias TalesForge.{GameSessions, Repo, UiManuscript}
  alias TalesForge.Schemas.Turn
  alias TalesForgeWeb.Layouts

  @shell "play-shell flex h-dvh flex-col overflow-y-auto lg:overflow-hidden"

  setup do
    {:ok, session} =
      GameSessions.create_session(%{name: "Manuscript Valley", adventure_id: "tin_valley"})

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
      {:ok, _scene} = GameSessions.ensure_scene(session)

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

    test "a page that is not the play page never asks for cover", %{conn: conn} do
      {:ok, _view, html} = conn |> log_in_admin("a@example.com", login: "fpahlen") |> live(~p"/")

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

  describe "the character sheet" do
    test "the sheet has Character, Visuals then Bookmarks, stats, and no Memories tab", %{
      conn: conn,
      session: session
    } do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(id="play-sheet")
        assert page =~ ~s(role="tablist")

        tabs =
          ~r/role="tab"[^>]*data-tab="(\w+)"/
          |> Regex.scan(page)
          |> Enum.map(&List.last/1)

        assert tabs == ["character", "visuals", "bookmarks"]
        refute page =~ "Memories"
        assert page =~ ~s(id="character-stats")
        assert page =~ "STR"
        # The in-flow Visuals and Character of the flag-off page are gone:
        # they live only inside the sheet.
        assert length(Regex.scan(~r/id="play-sheet"/, page)) == 1
      end
    end
  end

  describe "the portraits" do
    test "every person present has a seal or an own-content image", %{
      conn: conn,
      session: session
    } do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        people = length(Regex.scan(~r/<li[^>]*>\s*<div[^>]*data-ms-avatar/, page))

        marks =
          length(Regex.scan(~r/data-ms-avatar[^>]*>\s*(<span[^>]*aria-hidden="true"|<img)/, page))

        assert people >= 1
        assert marks == people
      end
    end
  end

  describe "Layouts.play/1" do
    test "the class is off by default and on with ui_manuscript" do
      assigns = %{}
      default = rendered_to_string(~H"<Layouts.play flash={%{}}>x</Layouts.play>")
      assert default =~ ~s(class="#{@shell}")
      refute default =~ "ui-manuscript"

      assigns = %{on: true}

      on =
        rendered_to_string(~H"<Layouts.play flash={%{}} ui_manuscript={@on}>x</Layouts.play>")

      assert on =~ ~s(class="#{@shell} ui-manuscript")
    end
  end

  describe "UiManuscript.enabled?/1" do
    test "on for everyone, including a login that is on no list and no login" do
      assert UiManuscript.enabled?("someone-else")
      assert UiManuscript.enabled?("fpahlen")
      assert UiManuscript.enabled?("")
      assert UiManuscript.enabled?(nil)
    end
  end
end
