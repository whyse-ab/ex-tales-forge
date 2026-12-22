defmodule TalesForgeWeb.PlayLive.SlashTest do
  # Slash command autocomplete in the play input (#916), on the live chronicle (#920).
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Characters
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Sessions

  setup %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Slash Tin Valley", adventure_id: "tin_valley"})

    {me, _marked, _list} = Characters.bookmarks(session.id)
    assert is_binary(me)

    TalesForge.DataCase.clear_chronicle!(session.id)
    Instance.chronicle(session.id, {:seed, world(me)})
    on_exit(fn -> stop(session.id) end)

    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    %{view: view, id: session.id, me: me}
  end

  # The player and Brenna at the inn. Brenna has stew in stock and a price for
  # bread, but no bread. The rope lies in the cellar, not here.
  defp world(me) do
    [
      %{"fact" => "thing", "id" => me, "name" => "Me", "kind" => "person"},
      %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
      %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item"},
      %{"fact" => "thing", "id" => "pouch", "name" => "small pouch", "kind" => "item"},
      %{"fact" => "thing", "id" => "stew", "name" => "stew", "kind" => "item"},
      %{"fact" => "thing", "id" => "bread", "name" => "bread", "kind" => "item"},
      %{"fact" => "thing", "id" => "rope", "name" => "rope", "kind" => "item"},
      %{"fact" => "at", "thing" => me, "place" => "inn"},
      %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
      %{"fact" => "at", "thing" => "axe", "place" => "inn"},
      %{"fact" => "at", "thing" => "pouch", "place" => "inn"},
      %{"fact" => "thing", "id" => "bar_counter", "name" => "bar counter", "kind" => "container"},
      %{"fact" => "at", "thing" => "bar_counter", "place" => "inn"},
      %{"fact" => "stock_in", "seller" => "brenna", "container" => "bar_counter"},
      %{"fact" => "at", "thing" => "stew", "place" => "bar_counter"},
      %{"fact" => "at", "thing" => "bread", "place" => "gone"},
      %{"fact" => "at", "thing" => "rope", "place" => "cellar"},
      %{"fact" => "purse", "who" => me, "copper" => 10},
      %{"fact" => "purse", "who" => "brenna", "copper" => 20},
      %{"fact" => "price", "seller" => "brenna", "item" => "stew", "copper" => 5},
      %{"fact" => "price", "seller" => "brenna", "item" => "bread", "copper" => 2},
      %{"fact" => "served", "seller" => "brenna", "item" => "stew"}
    ]
  end

  defp panel_location(html) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("dt.play-label")
    |> Enum.zip(html |> LazyHTML.from_fragment() |> LazyHTML.query("dt.play-label + dd"))
    |> Enum.find_value(fn {dt, dd} ->
      if String.trim(LazyHTML.text(dt)) == "Location", do: String.trim(LazyHTML.text(dd))
    end)
  end

  defp stop(id) do
    case Instance.whereis(id) do
      nil -> :ok
      pid -> GenServer.stop(pid)
    end
  end

  defp type(view, text), do: view |> form("#action-form", %{message: text}) |> render_change()

  defp chips(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#slash-suggestions button")
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
  end

  test "typing / shows the verbs allowed now, and nothing else", %{view: view} do
    type(view, "/")
    assert chips(view) == ["/look", "/leads", "/skills", "/pick up", "/buy", "/give", "/say"]
  end

  test "after a verb, the chips are its valid targets", %{view: view} do
    type(view, "/pick up ")
    assert chips(view) == ["axe", "small pouch"]

    type(view, "/buy ")
    assert chips(view) == ["stew from brenna"]
  end

  test "the axe is a target only while it lies here", %{view: view, id: id, me: me} do
    view |> form("#action-form", %{message: "/pick up axe"}) |> render_submit()

    assert Chronicle.inventory(Instance.chronicle(id, :chronicle), me) == [
             %{id: "axe", name: "axe", quantity: 1}
           ]

    type(view, "/pick up ")
    assert chips(view) == ["small pouch"]
  end

  test "the chips narrow as the player types more letters", %{view: view} do
    type(view, "/p")
    assert chips(view) == ["/pick up"]

    type(view, "/pick up s")
    assert chips(view) == ["small pouch"]

    type(view, "/pick up x")
    refute has_element?(view, "#slash-suggestions")
  end

  test "the arrow keys move the active chip and Enter or Tab fills the input", %{view: view} do
    type(view, "/")
    assert has_element?(view, ~s(#slash-suggestions [aria-selected="true"]), "/look")

    render_hook(view, "slash_key", %{"key" => "ArrowDown"})
    assert has_element?(view, ~s(#slash-suggestions [aria-selected="true"]), "/leads")

    render_hook(view, "slash_key", %{"key" => "ArrowDown"})
    assert has_element?(view, ~s(#slash-suggestions [aria-selected="true"]), "/skills")

    render_hook(view, "slash_key", %{"key" => "ArrowDown"})
    assert has_element?(view, ~s(#slash-suggestions [aria-selected="true"]), "/pick up")

    render_hook(view, "slash_key", %{"key" => "Enter"})
    assert_push_event(view, "slash_fill", %{text: "/pick up "})
    assert chips(view) == ["axe", "small pouch"]

    render_hook(view, "slash_key", %{"key" => "ArrowUp"})
    render_hook(view, "slash_key", %{"key" => "Tab"})
    assert_push_event(view, "slash_fill", %{text: "/pick up small pouch"})
  end

  # #1033: the hook name must be the full module name, or the hook does not mount.
  test "the action form mounts the SlashInput hook by its full name", %{view: view} do
    assert has_element?(
             view,
             ~s(#action-form[phx-hook="TalesForgeWeb.PlayComponents.SlashInput"])
           )

    refute has_element?(view, ~s(#action-form[phx-hook=".SlashInput"]))
  end

  test "a tap on the / button fills / and shows the verbs allowed now", %{view: view} do
    view |> element("#slash-open") |> render_click()
    assert_push_event(view, "slash_fill", %{text: "/"})
    assert chips(view) == ["/look", "/leads", "/skills", "/pick up", "/buy", "/give", "/say"]
  end

  test "a tap on a chip fills the input", %{view: view} do
    type(view, "/b")
    view |> element("#slash-suggestions button", "/buy") |> render_click()
    assert_push_event(view, "slash_fill", %{text: "/buy "})
    assert chips(view) == ["stew from brenna"]

    view |> element("#slash-suggestions button", "stew from brenna") |> render_click()
    assert_push_event(view, "slash_fill", %{text: "/buy stew from brenna"})
    refute has_element?(view, "#slash-suggestions")
  end

  test "a submitted slash command reaches the engine and records the facts",
       %{view: view, id: id, me: me} do
    view |> form("#action-form", %{message: "/buy stew from brenna"}) |> render_submit()

    assert has_element?(view, "[id$='-engine']", "You buy the stew from Brenna for 5 copper.")
    assert has_element?(view, "[id$='-gm']", "The stub narrates.")
    assert_push_event(view, "slash_fill", %{text: ""})

    rows = Instance.chronicle(id, :chronicle)
    assert Chronicle.purse(rows, me) == 5
    assert Chronicle.purse(rows, "brenna") == 25
    assert Chronicle.tick(rows) == 1
  end

  # #1015: a refusal is never in the story; the narration tells it.
  test "a refused slash command shows no engine text in the story", %{view: view} do
    html = view |> form("#action-form", %{message: "/give axe to nobody"}) |> render_submit()

    assert has_element?(view, "[id$='-player']", "/give axe to nobody")
    refute has_element?(view, "[id$='-engine']")
    refute html =~ ~r/engine|refuses/i
  end

  test "input without a leading / shows no chips and plays a normal turn", %{view: view} do
    type(view, "I look around the inn.")
    refute has_element?(view, "#slash-suggestions")

    html = view |> form("#action-form", %{message: "I look around the inn."}) |> render_submit()
    assert html =~ "I look around the inn."
    refute has_element?(view, "[id$='-engine']")
  end

  test "a verb with a missing argument shows a question in character and starts no turn",
       %{view: view, id: id} do
    Application.put_env(:ex_tales_forge, :chronicle_talk_lines, ["Sell what, friend?"])
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :chronicle_talk_lines) end)

    view |> form("#action-form", %{message: "/sell"}) |> render_submit()

    assert has_element?(view, "[id$='-player']", "/sell")
    assert has_element?(view, "[id$='-gm']", "Sell what, friend?")
    refute has_element?(view, "[id$='-engine']")
    assert Chronicle.tick(Instance.chronicle(id, :chronicle)) == 0
    assert TalesForge.Repo.aggregate(TalesForge.Game.Schemas.Turn, :count) == 0
  end

  # #1022, #1031: /look shows the Game Master prose only. The engine line
  # stays the narrator input and is not in the story.
  test "the story after /look on a real tin_valley session shows the prose and no engine line",
       %{conn: conn} do
    {:ok, session} = Sessions.create_session(%{name: "Look", adventure_id: "tin_valley"})
    on_exit(fn -> stop(session.id) end)
    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")

    view |> form("#action-form", %{message: "/look"}) |> render_submit()

    assert has_element?(view, "[id$='-gm']", "The stub narrates.")
    refute has_element?(view, "[id$='-engine']")
    refute render(view) =~ "People here:"
  end

  describe "a /go on a real tin_valley session (#947)" do
    test "the play panel shows the new place after /go market square", %{conn: conn} do
      {:ok, session} = Sessions.create_session(%{name: "Go panel", adventure_id: "tin_valley"})
      on_exit(fn -> stop(session.id) end)
      {:ok, view, html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
      assert panel_location(html) == "Valley Inn"

      view |> form("#action-form", %{message: "/go market square"}) |> render_submit()
      # The reply comes back over PubSub after the submit event (#1053).
      html = render(view)

      assert panel_location(html) == "Market Square"
      assert Sessions.get_session!(session.id).world_state["location_id"] == "market_square"
    end
  end

  test "/ask options show plain topic labels and only names the player knows (#1136)", %{
    view: view,
    id: id,
    me: me
  } do
    Instance.chronicle(
      id,
      {:seed,
       [
         %{"fact" => "knows", "who" => me, "person" => "brenna"},
         %{"fact" => "thing", "id" => "jessop", "name" => "Jessop Wray", "kind" => "person"},
         %{"fact" => "at", "thing" => "jessop", "place" => "inn"},
         %{
           "fact" => "hook",
           "id" => "maude_cottage",
           "text" => "Maude lives up the lane.",
           "names" => ["Maude"]
         },
         %{
           "fact" => "hook",
           "id" => "osric_shares",
           "text" => "Osric buys shares.",
           "names" => ["Osric"]
         },
         %{
           "fact" => "hook",
           "id" => "props_done_right",
           "text" => "Props must be cut right.",
           "names" => []
         },
         %{"fact" => "knows_hook", "npc" => "brenna", "hook" => "maude_cottage"},
         %{"fact" => "knows_hook", "npc" => "brenna", "hook" => "osric_shares"},
         %{"fact" => "knows_hook", "npc" => "jessop", "hook" => "props_done_right"}
       ]}
    )

    type(view, "/ask ")
    options = chips(view)

    assert "brenna about maude cottage" in options
    assert "brenna about osric shares" in options
    assert Enum.all?(options, &(not String.contains?(&1, "_")))
    assert Enum.all?(options, &(not String.contains?(String.downcase(&1), "jessop")))
  end
end
