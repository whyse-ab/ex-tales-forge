defmodule TalesForgeWeb.HomeLiveTest do
  use TalesForgeWeb.ConnCase

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Game.Sessions

  test "GET / renders the home live view for a team member", %{conn: conn} do
    conn = conn |> log_in_admin() |> get(~p"/")
    assert html_response(conn, 200) =~ "Swords of Tin Valley"
  end

  test "offers only Swords of Tin Valley, with its blurb and both ways in", %{conn: conn} do
    {:ok, view, html} = conn |> log_in_admin() |> live(~p"/")

    assert Regex.scan(~r/id="new-([a-z_]+)"/, html, capture: :all_but_first) == [["tin_valley"]]

    assert has_element?(view, "#new-tin_valley", "Swords of Tin Valley")

    assert has_element?(
             view,
             "#new-tin_valley",
             "You were the last sword Elin Harrow hired in Ferrow. Now you must get the widows' tin over the pass before winter shuts the road."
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

    session = Sessions.get_session!(session_id)
    assert session.name == "Swords of Tin Valley"
    assert session.world_state["adventure_id"] == "tin_valley"
  end

  test "a new tin_valley tale is named Swords of Tin Valley and starts in valley_inn",
       %{conn: conn} do
    {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

    view |> element("#quick-tin_valley") |> render_click()
    {"/play/" <> session_id, _flash} = assert_redirect(view)

    session = Sessions.get_session!(session_id)
    world = session.world_state
    assert session.name == "Swords of Tin Valley"
    assert world["location_id"] == "valley_inn"
    assert world["character"]["location_id"] == "valley_inn"

    assert world["situation_lines"] == [
             "It is the evening of your fourth day on the road. You have just come in from the cold behind Elin Harrow, with Ness Corrow and Aldo of Brennick."
           ]
  end

  test "a world that is not offered starts no new tale", %{conn: conn} do
    {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

    for adventure <- ["crossroads_ledger", "nope"] do
      assert render_hook(view, "new_session", %{"adventure" => adventure}) =~
               "Could not start a new session."
    end

    assert Sessions.list_sessions() == []
  end

  test "a hidden world is no way into character creation either", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/", flash: %{"error" => "Unknown adventure."}}}} =
             conn |> log_in_admin() |> live(~p"/new/crossroads_ledger")
  end

  test "a session already in a hidden world is listed and keeps playing", %{conn: conn} do
    conn = log_in_admin(conn)

    {:ok, session} =
      Sessions.create_session(%{name: "Old Crossroads", adventure_id: "crossroads_ledger"})

    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, ~s(#tale-#{session.id}[href="/play/#{session.id}"]))

    {:ok, _view, html} = live(conn, ~p"/play/#{session.id}")
    assert html =~ "Marta"

    assert {:ok, %{status: :processing}} =
             Sessions.submit_message(session.id, "search the inn")

    assert Sessions.get_session!(session.id).world_state["adventure_id"] ==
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
      {:ok, merrin} = Sessions.create_session(%{adventure_id: "tin_valley"})
      {:ok, nameless} = Sessions.create_session(%{adventure_id: "tin_valley"})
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
      for _ <- 1..7, do: {:ok, _} = Sessions.create_session(%{adventure_id: "tin_valley"})

      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

      assert view |> render() |> String.split(~s(id="tale-)) |> length() == 8

      assert view |> element("#your-tales") |> render() |> String.split("<li hidden") |> length() ==
               3

      assert has_element?(view, "#show-older", "Show older tales")
    end

    test "the page carries no orc copy", %{conn: conn} do
      {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})
      set_world(session, "Merrin", "Orc nest")

      {:ok, _view, html} = conn |> log_in_admin() |> live(~p"/")
      refute visible_text(html) =~ ~r/\borcs?\b/i
    end

    test "the header shows the player and Sign out", %{conn: conn} do
      {:ok, view, _html} = conn |> log_in_admin() |> live(~p"/")

      assert has_element?(view, "header", "tf-tester")
      assert has_element?(view, ~s(header a[href="/admin/logout"]), "Sign out")
    end

    # Text nodes only: the markup holds a random CSRF token.
    defp visible_text(html) do
      html |> LazyHTML.from_fragment() |> LazyHTML.to_tree() |> text_nodes() |> Enum.join(" ")
    end

    defp text_nodes(nodes) when is_list(nodes), do: Enum.flat_map(nodes, &text_nodes/1)
    defp text_nodes(text) when is_binary(text), do: [text]
    defp text_nodes({tag, _attrs, _children}) when tag in ["script", "style"], do: []
    defp text_nodes({_tag, _attrs, children}), do: text_nodes(children)
    defp text_nodes(_comment), do: []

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
        |> Sessions.get_session!()
        |> Map.fetch!(:world_state)
        |> Map.delete("character")
        |> Map.put("location_name", location)

      from(s in TalesForge.Game.Schemas.GameSession, where: s.id == ^session.id)
      |> TalesForge.Repo.update_all(set: [world_state: world])
    end

    defp set_updated_at(session, at) do
      from(s in TalesForge.Game.Schemas.GameSession, where: s.id == ^session.id)
      |> TalesForge.Repo.update_all(set: [updated_at: at])
    end
  end

  describe "Admin link" do
    test "a team member sees the Admin link and no environment badge, in the header only", %{
      conn: conn
    } do
      {:ok, _} = Sessions.create_session(%{name: "A tale", adventure_id: "tin_valley"})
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
