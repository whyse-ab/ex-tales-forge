defmodule TalesForgeWeb.PlayLiveManuscriptTest do
  @moduledoc """
  The Living Manuscript skin is a per-player flag (`UI_MANUSCRIPT` for all,
  `UI_MANUSCRIPT_FOR` for listed GitHub logins). Off, the page frame is the one
  it was before; on, it only gains the `ui-manuscript` class. Not async: it
  sets environment variables.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias TalesForge.{GameSessions, Repo, UiManuscript}
  alias TalesForge.Schemas.Turn
  alias TalesForgeWeb.Layouts

  @shell "play-shell flex h-dvh flex-col overflow-y-auto lg:overflow-hidden"

  setup do
    saved = for name <- ~w(UI_MANUSCRIPT UI_MANUSCRIPT_FOR), do: {name, System.get_env(name)}
    Enum.each(saved, fn {name, _value} -> System.delete_env(name) end)

    on_exit(fn ->
      for {name, value} <- saved do
        if value, do: System.put_env(name, value), else: System.delete_env(name)
      end
    end)

    {:ok, session} =
      GameSessions.create_session(%{name: "Manuscript Valley", adventure_id: "tin_valley"})

    {:ok, session: session}
  end

  defp play_html(conn, session, login) do
    {:ok, view, html} =
      conn |> log_in_admin("#{login}@example.com", login: login) |> live(~p"/play/#{session.id}")

    {html, render(view)}
  end

  describe "skin off" do
    test "the shell class is exactly today's and the class appears nowhere", %{
      conn: conn,
      session: session
    } do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(class="#{@shell}")
        refute page =~ "ui-manuscript"
      end
    end

    test "a login that is not on the list stays off while others are on", %{
      conn: conn,
      session: session
    } do
      System.put_env("UI_MANUSCRIPT_FOR", "alva, fpahlen")

      {html, connected} = play_html(conn, session, "someone-else")

      for page <- [html, connected] do
        assert page =~ ~s(class="#{@shell}")
        refute page =~ "ui-manuscript"
      end
    end
  end

  describe "skin on" do
    test "a listed login gets the class on the shell and nothing else changes", %{
      conn: conn,
      session: session
    } do
      System.put_env("UI_MANUSCRIPT_FOR", "alva, FPahlen")

      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(class="#{@shell} ui-manuscript")
        assert length(Regex.scan(~r/ui-manuscript/, page)) == 1
      end
    end

    test "UI_MANUSCRIPT turns it on for every player", %{conn: conn, session: session} do
      System.put_env("UI_MANUSCRIPT", "on")

      {html, _connected} = play_html(conn, session, "someone-else")

      assert html =~ ~s(class="#{@shell} ui-manuscript")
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

    test "off, no entry carries a role hook", %{conn: conn, session: session} do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ "The door 2 opens."
        refute page =~ "data-ms-role"
      end
    end

    test "on, a scene, two player lines and two GM turns carry their role", %{
      conn: conn,
      session: session
    } do
      System.put_env("UI_MANUSCRIPT_FOR", "fpahlen")

      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        roles = ~r/data-ms-role="(\w+)"/ |> Regex.scan(page) |> Enum.map(&List.last/1)
        assert Enum.frequencies(roles) == %{"scene" => 1, "player" => 2, "gm" => 2}
      end
    end
  end

  describe "the viewport" do
    @viewport ~s(<meta name="viewport" content="width=device-width, initial-scale=1)

    test "off, the viewport meta is exactly today's and nothing says cover", %{
      conn: conn,
      session: session
    } do
      {html, _connected} = play_html(conn, session, "fpahlen")

      assert html =~ ~s(#{@viewport}")
      refute html =~ "viewport-fit"
    end

    test "on, the play page asks for viewport-fit=cover, once", %{conn: conn, session: session} do
      System.put_env("UI_MANUSCRIPT_FOR", "fpahlen")

      {html, _connected} = play_html(conn, session, "fpahlen")

      assert html =~ ~s(#{@viewport}, viewport-fit=cover")
      assert length(Regex.scan(~r/viewport-fit=cover/, html)) == 1
    end

    test "a page that is not the play page never asks for cover", %{conn: conn} do
      System.put_env("UI_MANUSCRIPT_FOR", "fpahlen")

      {:ok, _view, html} = conn |> log_in_admin("a@example.com", login: "fpahlen") |> live(~p"/")

      refute html =~ "viewport-fit"
    end
  end

  describe "the input" do
    test "with the skin on it names the character and Act reads Write", %{
      conn: conn,
      session: session
    } do
      System.put_env("UI_MANUSCRIPT_FOR", "fpahlen")
      name = session.world_state["character"]["name"]

      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(placeholder="Speak as #{name}, or describe what you do…")
        assert page =~ ~r/>\s*Write\s*</
      end
    end

    test "with the skin off it is the old one", %{conn: conn, session: session} do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(placeholder="What do you do?")
        assert page =~ ~r/>\s*Act\s*</
        refute page =~ "Write"
      end
    end
  end

  describe "the character sheet" do
    test "off, there is no sheet, no stats and Character still sits below", %{
      conn: conn,
      session: session
    } do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        refute page =~ "play-sheet"
        refute page =~ "character-stats"
        refute page =~ "lesson pending"
        refute page =~ ~s(role="tablist")
        assert page =~ "Character &amp; gear" or page =~ "Character & gear"
      end
    end

    test "on, the sheet has Character then Visuals, stats, and no empty later tabs", %{
      conn: conn,
      session: session
    } do
      System.put_env("UI_MANUSCRIPT_FOR", "fpahlen")

      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(id="play-sheet")
        assert page =~ ~s(role="tablist")

        tabs =
          ~r/role="tab"[^>]*data-tab="(\w+)"/
          |> Regex.scan(page)
          |> Enum.map(&List.last/1)

        assert tabs == ["character", "visuals"]
        refute page =~ "Memories"
        refute page =~ "Bookmarks"
        assert page =~ ~s(id="character-stats")
        assert page =~ "STR"
        # The in-flow Visuals and Character of the flag-off page are gone:
        # they live only inside the sheet.
        assert length(Regex.scan(~r/id="play-sheet"/, page)) == 1
      end
    end
  end

  describe "the portraits" do
    test "off, Visuals has the plain avatars and no seal hooks", %{conn: conn, session: session} do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        refute page =~ "data-ms-avatar"
      end
    end

    test "on, every person present has a seal or an own-content image", %{
      conn: conn,
      session: session
    } do
      System.put_env("UI_MANUSCRIPT_FOR", "fpahlen")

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
    test "no login, no list: off" do
      refute UiManuscript.enabled?(nil)
      refute UiManuscript.enabled?("fpahlen")
    end

    test "matches a login in the list, ignoring case and spaces" do
      System.put_env("UI_MANUSCRIPT_FOR", " Alva ,FPahlen,, ")

      assert UiManuscript.enabled?("fpahlen")
      assert UiManuscript.enabled?("ALVA")
      refute UiManuscript.enabled?("fpahlen2")
      refute UiManuscript.enabled?("")
      refute UiManuscript.enabled?(nil)
    end

    test "UI_MANUSCRIPT on, true or 1 is on for everyone, anything else is off" do
      for on <- ~w(on true 1) do
        System.put_env("UI_MANUSCRIPT", on)
        assert UiManuscript.enabled?(nil)
      end

      System.put_env("UI_MANUSCRIPT", "off")
      refute UiManuscript.enabled?("fpahlen")
    end
  end
end
