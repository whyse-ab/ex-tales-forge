defmodule TalesForgeWeb.HomeLiveTest do
  use TalesForgeWeb.ConnCase, async: true

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.World

  test "GET / renders the Choose a World shelf for a signed-in viewer without auto-starting", %{
    conn: conn
  } do
    {:ok, view, html} = conn |> log_in_admin() |> live(~p"/")

    assert html =~ "Choose a World"
    assert html =~ "Step into a world and take up a tale."
    assert Sessions.list_sessions() == []

    # Merovingia (playable)
    assert has_element?(view, ~s(#world-merovingia[data-status="playable"]))
    assert has_element?(view, "#world-merovingia", "LOW-MAGIC FRONTIER")
    assert has_element?(view, "#world-merovingia", "Merovingia")

    assert has_element?(
             view,
             "#world-merovingia",
             "Twelve rival baronies beneath a crown too heavy for the boy who wears it."
           )

    assert has_element?(view, "#world-merovingia", "1 tale available")

    assert has_element?(
             view,
             ~s(#world-merovingia img[src="/images/prologue/tin_valley/the_narrows.webp"])
           )

    assert has_element?(
             view,
             ~s(#enter-merovingia[href="/worlds/merovingia"]),
             "Enter Merovingia"
           )

    # London, 1888 (coming soon, non-clickable)
    assert has_element?(view, ~s(#world-london_1888[data-status="coming_soon"]))
    assert has_element?(view, "#world-london_1888", "VICTORIAN GOTHIC HORROR")
    assert has_element?(view, "#world-london_1888", "London, 1888")
    assert has_element?(view, "#world-london_1888", "COMING SOON")
    assert has_element?(view, "#world-london_1888", "Coming soon")

    assert has_element?(
             view,
             ~s(#world-london_1888 img[src="/images/worlds/london_1888.webp"])
           )

    assert has_element?(view, "#world-london_1888 .ms-home-seal", "COMING SOON")
    refute has_element?(view, "#world-london_1888 svg")
    refute has_element?(view, "#world-london_1888 a")
    refute has_element?(view, "#world-london_1888 button")

    # Old home layout and quick-start are gone
    refute html =~ "Your tales"
    refute html =~ "or start at once as Elara Voss"
  end

  test "the home page speaks to players: no tech words, no price promise", %{conn: conn} do
    {:ok, _view, html} = conn |> log_in_admin() |> live(~p"/")
    text = html |> LazyHTML.from_document() |> LazyHTML.query("main") |> LazyHTML.text()

    for banned <- ["BEAM", "LiveView", "LLM", "prompt", "d20", "first character is free"] do
      refute text =~ banned
    end
  end

  describe "returning-player bookmark ribbon" do
    test "hidden when the player has no resumable tale", %{conn: conn} do
      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")
      refute has_element?(view, "#resume-ribbon")
    end

    test "hidden when the player only has ended or dead sessions", %{conn: conn} do
      {:ok, ended} = Sessions.create_session(%{adventure_id: "tin_valley"})

      from(s in GameSession, where: s.id == ^ended.id)
      |> Repo.update_all(set: [status: "completed"])

      {:ok, dead} = Sessions.create_session(%{adventure_id: "tin_valley"})
      from(s in GameSession, where: s.id == ^dead.id) |> Repo.update_all(set: [status: "dead"])

      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")
      refute has_element?(view, "#resume-ribbon")
    end

    test "shown for an active session and links straight to /play/:id", %{conn: conn} do
      {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})

      from(c in TalesForge.Characters.Schemas.GameCharacter,
        where: c.game_session_id == ^session.id
      )
      |> Repo.update_all(set: [name: "Borin Stoneheart"])

      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

      assert has_element?(view, "#resume-ribbon", "Continue your tale")
      assert has_element?(view, "#resume-ribbon", "Borin Stoneheart")
      assert has_element?(view, "#resume-ribbon", "Swords of Tin Valley")
      assert has_element?(view, ~s(#resume-tale[href="/play/#{session.id}"]), "Resume")
    end

    test "shown for an unnamed unfinished draft with Unnamed hero fallback", %{conn: conn} do
      {:ok, draft_id} = TalesForge.Characters.Drafts.create("tf-tester", CC.new("tin_valley"))

      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

      assert has_element?(view, "#resume-ribbon", "Unnamed hero")
      assert has_element?(view, "#resume-ribbon", "Swords of Tin Valley")

      assert has_element?(
               view,
               ~s(#resume-tale[href="/new/tin_valley/#{draft_id}"]),
               "Resume"
             )
    end
  end

  describe "Admin link" do
    test "a team member sees the Admin link and no environment badge, in the header only", %{
      conn: conn
    } do
      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

      assert has_element?(view, ~s(header a[href="/admin"]), "Admin")
      assert has_element?(view, ~s(header a[href="/admin/logout"]), "Sign out")
      refute has_element?(view, "header [data-role]")
      refute has_element?(view, "header #env-badge")
      refute render(view) =~ ~r/href="[^"]*playtest/
      refute has_element?(view, ~s(main a[href^="/admin"]))
    end

    test "the page without an admin shows no Admin link" do
      worlds = Enum.map(World.worlds(), &{&1, length(World.world_adventures(&1.id))})

      html =
        render_component(&TalesForgeWeb.HomeComponents.home_page/1,
          flash: %{},
          player: "tove",
          worlds: worlds,
          latest_tale: nil
        )

      assert html =~ "tove"
      refute html =~ ~s(href="/admin")
      refute html =~ "data-role"
    end
  end
end
