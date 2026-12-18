defmodule TalesForgeWeb.PlayLive.ChronicleReloadTest do
  # Issue #1043: chronicle-only entries stay in the story after reloading the play page.
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Characters
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  setup %{conn: conn} do
    {:ok, session} =
      Sessions.create_session(%{name: "Reload Tin Valley", adventure_id: "tin_valley"})

    {me, _marked, _list} = Characters.bookmarks(session.id)
    assert is_binary(me)

    TalesForge.DataCase.clear_chronicle!(session.id)
    Instance.chronicle(session.id, {:seed, world(me)})

    on_exit(fn ->
      Application.delete_env(:ex_tales_forge, :chronicle_talk_reads)
      Application.delete_env(:ex_tales_forge, :chronicle_talk_lines)

      case Instance.whereis(session.id) do
        nil -> :ok
        pid -> GenServer.stop(pid)
      end
    end)

    %{conn: log_in_admin(conn), session: session, me: me}
  end

  test "look, /skills and ok after an ale offer survive a play page reload between turns", %{
    conn: conn,
    session: session
  } do
    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 1,
      player_action: "I ask Brenna what she has on tap.",
      narrative: "Brenna sets a mug on the counter: two copper for an ale."
    })

    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{"look" => "/look"})

    Application.put_env(:ex_tales_forge, :chronicle_talk_lines, [
      "Lanterns sway over the worn oak bar.",
      "You take stock of your craft.",
      "You slide two copper across the counter and lift the foaming mug."
    ])

    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")

    view |> form("#action-form", %{message: "look"}) |> render_submit()
    view |> form("#action-form", %{message: "/skills"}) |> render_submit()
    view |> form("#action-form", %{message: "ok"}) |> render_submit()

    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 2,
      player_action: "I take a seat by the hearth.",
      narrative: "The fire crackles beside your boots."
    })

    # Remount the play page (reload).
    {:ok, _reloaded, html} = live(conn, ~p"/play/#{session.id}")

    story = story_entries(html)

    assert story == [
             {"player", "I ask Brenna what she has on tap."},
             {"gm", "Brenna sets a mug on the counter: two copper for an ale."},
             {"player", "look"},
             {"gm", "Lanterns sway over the worn oak bar."},
             {"player", "/skills"},
             {"engine", skills_engine_line(story)},
             {"gm", "You take stock of your craft."},
             {"player", "ok"},
             {"engine", "You buy the ale from Brenna for 2 copper."},
             {"gm", "You slide two copper across the counter and lift the foaming mug."},
             {"player", "I take a seat by the hearth."},
             {"gm", "The fire crackles beside your boots."}
           ]

    assert skills_engine_line(story) =~ ~r/Your skills:|You have no skills yet./
  end

  test "clarifying questions and refusals stay in the story after reload with no engine line", %{
    conn: conn,
    session: session
  } do
    Application.put_env(:ex_tales_forge, :chronicle_talk_lines, [
      "Sell what, friend?",
      "There is no one by that name here."
    ])

    {:ok, view, _html} = live(conn, ~p"/play/#{session.id}")

    view |> form("#action-form", %{message: "/sell"}) |> render_submit()
    view |> form("#action-form", %{message: "/give axe to nobody"}) |> render_submit()

    {:ok, _reloaded, html} = live(conn, ~p"/play/#{session.id}")

    assert story_entries(html) == [
             {"player", "/sell"},
             {"gm", "Sell what, friend?"},
             {"player", "/give axe to nobody"},
             {"gm", "There is no one by that name here."}
           ]
  end

  defp skills_engine_line(story) do
    Enum.find_value(story, fn
      {"engine", text} -> if text =~ "skills", do: text
      _ -> nil
    end)
  end

  defp story_entries(html) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("[data-ms-role]")
    |> Enum.map(fn el ->
      [role] = LazyHTML.attribute(el, "data-ms-role")

      text =
        el
        |> LazyHTML.query(".play-narrative-body")
        |> LazyHTML.text()
        |> String.trim()

      {role, text}
    end)
    |> Enum.reject(fn {role, _} -> role == "scene" end)
  end

  defp world(me) do
    [
      %{"fact" => "thing", "id" => me, "name" => "Me", "kind" => "person"},
      %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
      %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item"},
      %{"fact" => "thing", "id" => "ale", "name" => "ale", "kind" => "item"},
      %{"fact" => "at", "thing" => me, "place" => "inn"},
      %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
      %{"fact" => "at", "thing" => "axe", "place" => me},
      %{"fact" => "thing", "id" => "bar_counter", "name" => "bar counter", "kind" => "container"},
      %{"fact" => "at", "thing" => "bar_counter", "place" => "inn"},
      %{"fact" => "stock_in", "seller" => "brenna", "container" => "bar_counter"},
      %{"fact" => "at", "thing" => "ale", "place" => "bar_counter"},
      %{"fact" => "purse", "who" => me, "copper" => 10},
      %{"fact" => "purse", "who" => "brenna", "copper" => 20},
      %{"fact" => "price", "seller" => "brenna", "item" => "ale", "copper" => 2},
      %{"fact" => "served", "seller" => "brenna", "item" => "ale"},
      %{
        "fact" => "offer",
        "seller" => "brenna",
        "to" => me,
        "item" => "ale",
        "quantity" => 1,
        "copper" => 2
      }
    ]
  end
end
