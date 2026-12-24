defmodule TalesForgeWeb.PlayLive.TinValleyPolishTest do
  # Issue #1056: /skills lists skills only, the / button keeps the chips open,
  # punctuation-only input shows a hint, and bought ale shows in the inventory.
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  setup %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Polish Tin Valley", adventure_id: "tin_valley"})

    {me, _marked, _list} = Characters.bookmarks(session.id)
    assert is_binary(me)
    _ = Chronicle.run(session.id, :start)

    Application.put_env(:ex_tales_forge, :chronicle_talk_pid, self())

    on_exit(fn ->
      Application.delete_env(:ex_tales_forge, :chronicle_talk_pid)

      case Instance.whereis(session.id) do
        nil -> :ok
        pid -> GenServer.stop(pid)
      end
    end)

    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    %{conn: log_in_admin(conn), view: view, id: session.id, me: me}
  end

  defp rows(id), do: Instance.chronicle(id, :chronicle)

  defp story(html) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("[data-ms-role]")
    |> Enum.map(fn el ->
      [role] = LazyHTML.attribute(el, "data-ms-role")
      {role, el |> LazyHTML.text() |> String.trim()}
    end)
  end

  defp chips(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#slash-suggestions button")
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
  end

  defp inventory_names(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("h3.play-label + ul li")
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.replace(~r/\s+/, " ") |> String.trim()))
  end

  describe "/skills (#1055)" do
    test "shows the skill list only, calls no narrator, and stays the same after reload", %{
      conn: conn,
      view: view,
      id: id
    } do
      view |> form("#action-form", %{message: "/skills"}) |> render_submit()
      first = story(render(view))

      assert [{"player", _said}, {"engine", line}] =
               Enum.drop_while(first, fn {_role, text} ->
                 not String.ends_with?(text, "/skills")
               end)

      assert line =~ ~r/Your skills:|You have no skills yet./
      refute_received {:llm_speak, _system, _user}
      refute_received {:jev_read, "/skills", _menu}

      {:ok, _reloaded, html} = live(conn, ~p"/play/#{id}")
      assert story(html) == first
      refute_received {:llm_speak, _system, _user}
    end
  end

  describe "/leads (#1241)" do
    test "shows the leads only, calls no narrator, and stays the same after reload", %{
      conn: conn,
      view: view,
      id: id
    } do
      view |> form("#action-form", %{message: "/leads"}) |> render_submit()
      first = story(render(view))

      assert [{"player", said}, {"engine", "You have no leads yet."}] =
               Enum.drop_while(first, fn {_role, text} ->
                 not String.ends_with?(text, "/leads")
               end)

      assert String.ends_with?(said, "/leads")

      refute_received {:llm_speak, _system, _user}
      refute_received {:jev_read, "/leads", _menu}

      {:ok, _reloaded, html} = live(conn, ~p"/play/#{id}")
      assert story(html) == first
    end
  end

  describe "the / button (#1054)" do
    test "a stale slash_type after the / button is undone by the change the fill sends", %{
      view: view
    } do
      view |> element("#slash-open") |> render_click()
      assert_push_event(view, "slash_fill", %{text: "/"})
      assert "/look" in chips(view)

      # A change event with the old input text that reaches the server after the pick.
      view |> form("#action-form", %{message: "hello"}) |> render_change()
      assert chips(view) == []

      # The SlashInput hook sends the filled text as an input event after slash_fill.
      view |> form("#action-form", %{message: "/"}) |> render_change()
      assert "/look" in chips(view)
      assert "/skills" in chips(view)
    end

    test "the SlashInput hook sends the filled text as an input event", _ctx do
      source = File.read!("lib/ex_tales_forge_web/components/play_components.ex")
      [hook] = Regex.run(~r/this\.handleEvent\("slash_fill".*?\n              \}\)/s, source)
      assert hook =~ ~s|input.dispatchEvent(new Event("input", {bubbles: true}))|
    end
  end

  describe "punctuation-only input (#983, #984)" do
    test "?, ?? and ... show a hint, start no turn and call no model", %{view: view, id: id} do
      purse = Chronicle.purse(rows(id), Characters.bookmarks(id) |> elem(0))
      turns = Repo.aggregate(Turn, :count)

      for text <- ["?", "??", "..."] do
        view |> form("#action-form", %{message: text}) |> render_submit()
        html = render(view)
        assert html =~ "Say what you do, or type / for commands."

        assert Enum.any?(story(html), fn {role, t} ->
                 role == "player" and String.ends_with?(t, text)
               end)
      end

      refute_received {:jev_read, _text, _menu}
      refute_received {:llm_speak, _system, _user}
      assert Repo.aggregate(Turn, :count) == turns
      assert Chronicle.purse(rows(id), Characters.bookmarks(id) |> elem(0)) == purse
      assert Chronicle.open_offer(rows(id), Characters.bookmarks(id) |> elem(0)) == nil
    end

    test "Who? plays as today", %{view: view, id: id} do
      view |> form("#action-form", %{message: "Who?"}) |> render_submit()
      refute render(view) =~ "Say what you do, or type / for commands."
      assert Repo.aggregate(Turn, :count) >= 0
      assert_received {:jev_read, "Who?", _menu}
      _ = id
    end
  end

  describe "bought items in the inventory (#983)" do
    test "/buy ale puts the ale in the Character tab inventory and takes the coins", %{
      view: view,
      id: id,
      me: me
    } do
      purse = Chronicle.purse(rows(id), me)
      view |> form("#action-form", %{message: "/buy ale from brenna holt"}) |> render_submit()

      assert Chronicle.purse(rows(id), me) == purse - 2
      assert Enum.any?(Chronicle.inventory(rows(id), me), &(&1.id == "ale_mug"))
      assert Enum.any?(inventory_names(view), &(&1 =~ "Ale"))
    end

    test "an ale offer and yes puts the ale in the inventory", %{view: view, id: id, me: me} do
      innkeep = slug_id(id, "innkeep")
      TalesForge.Game.Chronicle.Talk.player(id, innkeep, "/offer ale")
      assert %{item: "ale_mug"} = Chronicle.open_offer(rows(id), me)
      purse = Chronicle.purse(rows(id), me)

      view |> form("#action-form", %{message: "yes"}) |> render_submit()

      assert Chronicle.purse(rows(id), me) == purse - 2
      assert Enum.any?(Chronicle.inventory(rows(id), me), &(&1.id == "ale_mug"))
      assert Enum.any?(inventory_names(view), &(&1 =~ "Ale"))
    end

    test "accepting a room for the night takes the coins and puts no room in the inventory", %{
      view: view,
      id: id,
      me: me
    } do
      brenna = slug_id(id, "innkeep")

      Sessions.submit_message(id, "/say How much is a room for the night? to brenna")

      assert %{item: "room_night"} = Chronicle.open_offer(rows(id), me)
      purse = Chronicle.purse(rows(id), me)

      Sessions.submit_message(id, "/accept")
      html = render(view)

      assert Chronicle.purse(rows(id), me) == purse - 30
      refute Enum.any?(Chronicle.inventory(rows(id), me), &(&1.id == "room_night"))
      refute html =~ "Room and Bed"
      _ = brenna
    end
  end

  defp slug_id(id, slug), do: TalesForge.Game.Chronicle.Session.id(id, slug) || slug
end
