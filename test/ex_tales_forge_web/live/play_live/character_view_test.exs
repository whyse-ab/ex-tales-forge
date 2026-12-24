defmodule TalesForgeWeb.PlayLive.CharacterViewTest do
  # Issue #1184: a click on a character opens the Character view of the right page.
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias TalesForge.Characters
  alias TalesForge.Characters.Cast
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions
  alias TalesForgeWeb.PlayCharacterView

  doctest TalesForge.Game.ShortLabel
  doctest PlayCharacterView

  setup %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Character view", adventure_id: "tin_valley"})

    _ = Chronicle.run(session.id, :start)

    on_exit(fn ->
      case Instance.whereis(session.id) do
        nil -> :ok
        pid -> GenServer.stop(pid)
      end
    end)

    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    %{view: view, session: session}
  end

  defp open(view, scope, id),
    do: view |> element("#{scope} [data-character=#{id}]") |> render_click()

  test "a click in Present opens the Character view and Back to scene closes it", %{view: view} do
    open(view, "#play-sheet-panel-scene", "elin_harrow")
    assert has_element?(view, "#character-view")
    assert_push_event(view, "ms:open-tab", %{tab: "scene"})

    view |> element("#back-to-scene", "← Back to scene") |> render_click()
    refute has_element?(view, "#character-view")
    assert has_element?(view, "#play-sheet-panel-scene", "Present")
  end

  test "a click on a known character in Bookmarks opens the Character view", %{view: view} do
    assert has_element?(view, "#bookmarks-characters [data-character=ness_corrow]")
    refute has_element?(view, "#bookmarks-characters [data-character=marit_harrow]")

    open(view, "#bookmarks-characters", "ness_corrow")
    assert has_element?(view, "#play-sheet-panel-scene #character-name", "Ness Corrow")
    view |> element("#back-to-scene") |> render_click()
    refute has_element?(view, "#character-view")
  end

  test "a known character shows the portrait, the name, the role and what you know", %{
    view: view
  } do
    open(view, "#play-sheet-panel-scene", "elin_harrow")
    html = view |> element("#character-view") |> render()

    assert html =~ "elin_harrow_portrait"
    refute html =~ "character-silhouette"
    assert has_element?(view, "#character-name", "Elin Harrow")
    assert has_element?(view, "#character-role", "Recruiter")
    assert has_element?(view, "#character-known", "Sixteen, Marit")
    refute has_element?(view, "#character-known", "Lean sellsword")
  end

  test "a stranger shows a silhouette and the appearance, with no name, role or GM notes", %{
    view: view,
    session: session
  } do
    open(view, "#play-sheet-panel-scene", "marit_harrow")
    html = view |> element("#character-view") |> render()

    assert has_element?(view, "#character-silhouette", "?")
    assert has_element?(view, "#character-name", "straight-backed")
    refute has_element?(view, "#character-role")
    refute html =~ "Marit"
    refute html =~ "marit_harrow_portrait"
    assert has_element?(view, "#character-known", "You know them by sight")

    detail = session.id |> Characters.cast() |> Map.fetch!("marit_harrow") |> Cast.details()

    for {key, value} <- detail, key not in ["appearance"], is_binary(value), value != "" do
      refute html =~ value
    end
  end

  test "stranger labels in Present stay short and plain", %{view: view} do
    labels =
      view
      |> element("#play-sheet-panel-scene")
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("[data-character] p.truncate:first-child")
      |> Enum.map(&LazyHTML.text/1)
      |> Enum.map(&String.trim/1)

    assert "Stout woman in a flour-dusted apron" in labels

    for label <- labels do
      assert length(String.split(label)) <= 6
      refute label =~ "_"
    end
  end

  test "What you know shows starting and earned memories, never another character's" do
    character = %{
      id: "ness_corrow",
      name: "Ness Corrow",
      role: "sellsword",
      known?: true,
      portrait_url: nil
    }

    memories = [
      %{"title" => "Ness Corrow", "text" => "Lean sellsword."},
      %{"key" => "coin:ness", "title" => "Coin for Ness Corrow", "text" => "You paid her."},
      %{"title" => "Old Rook", "text" => "Hidden plan of the guild."}
    ]

    html =
      render_component(&PlayCharacterView.character_view/1,
        character: character,
        memories: memories
      )

    assert html =~ "Lean sellsword."
    assert html =~ "You paid her."
    refute html =~ "Hidden plan"
  end

  test "What you know skips a memory that names the character only in the text (#1190)" do
    memories = [
      %{"title" => "Ness Corrow", "text" => "Lean sellsword."},
      %{"title" => "Elin Harrow", "text" => "She went quiet when Ness asked."},
      %{"title" => "Aldo of Brennick", "text" => "He stood between Ness and Elin."},
      %{"title" => "Met Marit Harrow", "text" => "Elin's mother."}
    ]

    ness = PlayCharacterView.about(memories, %{name: "Ness Corrow", known?: true})
    assert Enum.map(ness, & &1["title"]) == ["Ness Corrow"]

    elin = PlayCharacterView.about(memories, %{name: "Elin Harrow", known?: true})
    assert Enum.map(elin, & &1["title"]) == ["Elin Harrow"]

    marit = PlayCharacterView.about(memories, %{name: "Marit Harrow", known?: true})
    assert Enum.map(marit, & &1["title"]) == ["Met Marit Harrow"]
  end

  test "What you know matches the full name, not the first word (#1190)" do
    memories = [
      %{"title" => "Old Rook", "text" => "A teamster."},
      %{"title" => "Old mine tunnel", "text" => "Dark and wet."}
    ]

    rook = PlayCharacterView.about(memories, %{name: "Old Rook", known?: true})
    assert Enum.map(rook, & &1["title"]) == ["Old Rook"]
  end

  test "What you know is empty for a blank name (#1190)" do
    memories = [%{"title" => "Old Rook", "text" => "A teamster."}]

    assert PlayCharacterView.about(memories, %{name: "", known?: true}) == []
    assert PlayCharacterView.about(memories, %{name: "   ", known?: true}) == []
  end

  test "What you know shows a mind observation for Aldo and never shows Secret, Tells or When pressed (#1238)",
       %{
         conn: conn,
         session: session
       } do
    alias TalesForge.Game.Chronicle.Cast
    alias TalesForge.Game.Chronicle.Memories
    alias TalesForge.Game.Chronicle.Session, as: ChronicleSession

    player = Cast.player(session.id)
    aldo_id = ChronicleSession.id(session.id, "aldo_of_brennick")

    rows = Chronicle.load(session.id)

    obs =
      Memories.mind(rows, %{
        character_id: "aldo_of_brennick",
        name: "Aldo of Brennick",
        turn_number: 1,
        text: "Aldo of Brennick went cold when pressed."
      })

    _ =
      Chronicle.run(
        session.id,
        {:seed, [%{"fact" => "knows", "who" => player, "person" => aldo_id}]}
      )

    for row <- obs do
      _ = Chronicle.run(session.id, {:seed, [row.payload]})
    end

    {:ok, fresh_view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    open(fresh_view, "#play-sheet-panel-scene", "aldo_of_brennick")
    html = fresh_view |> element("#character-view") |> render()

    assert has_element?(
             fresh_view,
             "#character-known",
             "Aldo of Brennick went cold when pressed."
           )

    refute html =~ "## Secret"
    refute html =~ "## Tells"
    refute html =~ "## When pressed"
    refute html =~ "Guild"
  end
end
