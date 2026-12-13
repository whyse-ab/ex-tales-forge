defmodule TalesForgeWeb.HomeLiveTest do
  use TalesForgeWeb.ConnCase

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.GameSessions

  test "GET / renders the home live view for a team member", %{conn: conn} do
    conn = conn |> log_in_admin() |> get(~p"/")
    assert html_response(conn, 200) =~ "Tin Valley"
  end

  test "offers only Tin Valley, with its blurb and both ways in", %{conn: conn} do
    {:ok, view, html} = conn |> log_in_admin() |> live(~p"/")

    assert Regex.scan(~r/id="new-([a-z_]+)"/, html, capture: :all_but_first) == [["tin_valley"]]

    assert has_element?(view, "#new-tin_valley", "Tin Valley")

    assert has_element?(
             view,
             "#new-tin_valley",
             "A mining valley on the border of Vallombre, and a guild in a hurry."
           )

    assert has_element?(
             view,
             ~s(#create-tin_valley[href="/new/tin_valley"]),
             "Create a character"
           )

    assert has_element?(view, "#quick-tin_valley", "or start at once as Elara Voss")
    refute html =~ "Crossroads"
  end

  test "the home page speaks to players: no tech words, no price promise", %{conn: conn} do
    {:ok, _view, html} = conn |> log_in_admin() |> live(~p"/")
    text = html |> LazyHTML.from_document() |> LazyHTML.query("main") |> LazyHTML.text()

    for banned <- ["BEAM", "LiveView", "LLM", "prompt", "d20", "first character is free"] do
      refute text =~ banned
    end
  end

  test "quick start names the session after the adventure", %{conn: conn} do
    {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

    view |> element("#quick-tin_valley") |> render_click()
    {path, _flash} = assert_redirect(view)
    "/play/" <> session_id = path

    session = GameSessions.get_session!(session_id)
    assert session.name == "Tin Valley"
    assert session.world_state["adventure_id"] == "tin_valley"
  end

  test "a world that is not offered starts no new tale", %{conn: conn} do
    {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

    for adventure <- ["crossroads_ledger", "nope"] do
      assert render_hook(view, "new_session", %{"adventure" => adventure}) =~
               "Could not start a new session."
    end

    assert GameSessions.list_sessions() == []
  end

  test "a hidden world is no way into character creation either", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/", flash: %{"error" => "Unknown adventure."}}}} =
             conn |> log_in_admin() |> live(~p"/new/crossroads_ledger")
  end

  test "a session already in a hidden world is listed and keeps playing", %{conn: conn} do
    conn = log_in_admin(conn)

    {:ok, session} =
      GameSessions.create_session(%{name: "Old Crossroads", adventure_id: "crossroads_ledger"})

    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, ~s(#tale-#{session.id}[href="/play/#{session.id}"]))

    {:ok, _view, html} = live(conn, ~p"/play/#{session.id}")
    assert html =~ "Marta"

    assert {:ok, %{status: :processing}} =
             GameSessions.submit_message(session.id, "search the inn")

    assert GameSessions.get_session!(session.id).world_state["adventure_id"] ==
             "crossroads_ledger"
  end

  test "every offered adventure has its map on the card" do
    for adventure <- TalesForge.World.Adventures.offered() do
      assert File.exists?("priv/static/images/adventures/#{adventure.id}.jpg")
    end
  end

  describe "Your tales" do
    test "a new player sees the inn-door line and the card, and no list", %{conn: conn} do
      {:ok, view, html} = conn |> log_in_admin() |> live(~p"/")

      assert html =~ "You haven’t yet pushed through the inn door."
      assert has_element?(view, "#new-tin_valley")
      refute has_element?(view, "#your-tales")
      refute html =~ "Your tales"
    end

    test "rows read as name, place, last played and status, newest first", %{conn: conn} do
      {:ok, merrin} = GameSessions.create_session(%{adventure_id: "tin_valley"})
      {:ok, nameless} = GameSessions.create_session(%{adventure_id: "tin_valley"})
      set_world(merrin, "Merrin", "Market Square")
      set_world(nameless, nil, "Valley Inn")
      set_updated_at(merrin, DateTime.add(DateTime.utc_now(), -2, :hour))
      set_updated_at(nameless, DateTime.add(DateTime.utc_now(), -10, :minute))

      {:ok, view, html} = conn |> log_in_admin() |> live(~p"/")

      assert Regex.scan(~r/id="tale-([0-9a-f-]+)"/, html, capture: :all_but_first) ==
               [[nameless.id], [merrin.id]]

      assert has_element?(view, "#tale-#{merrin.id}", "Merrin")
      assert has_element?(view, "#tale-#{merrin.id}", "Tin Valley · Market Square")
      assert has_element?(view, "#tale-#{merrin.id}", "2 hours ago · In the middle of a scene")
      assert has_element?(view, "#tale-#{nameless.id}", "Unnamed hero")
      assert has_element?(view, "#tale-#{nameless.id}", "Name them when you return")
      refute html =~ "Example data"
    end

    test "an unfinished character resumes its draft, and only the owner's is listed", %{
      conn: conn
    } do
      {:ok, mine} = TalesForge.Characters.Drafts.create("tf-tester", CC.new("tin_valley"))
      {:ok, _theirs} = TalesForge.Characters.Drafts.create("someone-else", CC.new("tin_valley"))

      {:ok, view, html} = conn |> log_in_admin() |> live(~p"/")

      assert Regex.scan(~r/id="tale-([0-9a-f-]+)"/, html, capture: :all_but_first) == [[mine]]

      assert has_element?(
               view,
               ~s(#tale-#{mine}[href="/new/tin_valley/#{mine}"]),
               "Character not finished"
             )
    end

    test "five rows show; the older ones wait behind Show older tales", %{conn: conn} do
      for _ <- 1..7, do: {:ok, _} = GameSessions.create_session(%{adventure_id: "tin_valley"})

      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

      assert view |> render() |> String.split(~s(id="tale-)) |> length() == 8

      assert view |> element("#your-tales") |> render() |> String.split("<li hidden") |> length() ==
               3

      assert has_element?(view, "#show-older", "Show older tales")
    end

    test "the page carries no orc copy", %{conn: conn} do
      {:ok, session} = GameSessions.create_session(%{adventure_id: "tin_valley"})
      set_world(session, "Merrin", "Orc nest")

      {:ok, _view, html} = conn |> log_in_admin() |> live(~p"/")
      refute html =~ ~r/orc/i
    end

    test "the header shows the player and Sign out", %{conn: conn} do
      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

      assert has_element?(view, "header", "tf-tester")
      assert has_element?(view, ~s(header a[href="/admin/logout"]), "Sign out")
    end

    defp set_world(session, name, location) do
      character =
        from(c in TalesForge.Characters.Schemas.GameCharacter,
          where: c.game_session_id == ^session.id
        )

      if name,
        do: TalesForge.Repo.update_all(character, set: [name: name]),
        else: TalesForge.Repo.delete_all(character)

      world =
        session.id
        |> GameSessions.get_session!()
        |> Map.fetch!(:world_state)
        |> Map.delete("character")
        |> Map.put("location_name", location)

      from(s in TalesForge.Schemas.GameSession, where: s.id == ^session.id)
      |> TalesForge.Repo.update_all(set: [world_state: world])
    end

    defp set_updated_at(session, at) do
      from(s in TalesForge.Schemas.GameSession, where: s.id == ^session.id)
      |> TalesForge.Repo.update_all(set: [updated_at: at])
    end
  end

  describe "Admin link" do
    test "a team member sees the Admin link and no environment badge, in the header only", %{
      conn: conn
    } do
      {:ok, _} = GameSessions.create_session(%{name: "A tale", adventure_id: "tin_valley"})
      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

      assert has_element?(view, ~s(header a[href="/admin"]), "Admin")
      refute has_element?(view, "header [data-role]")
      refute has_element?(view, "header #env-badge")
      refute render(view) =~ ~r/href="[^"]*playtest/
      refute has_element?(view, ~s(main a[href^="/admin"]))
    end

    test "the page without an admin shows neither" do
      html =
        render_component(&TalesForgeWeb.HomeComponents.home_page/1,
          flash: %{},
          player: "tove",
          adventures: TalesForge.World.Adventures.offered(),
          tales: []
        )

      assert html =~ "tove"
      refute html =~ ~s(href="/admin")
      refute html =~ "data-role"
    end
  end
end
