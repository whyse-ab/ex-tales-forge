defmodule TalesForgeWeb.PlayLiveVisualsTest do
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Characters.{Moment, Person, Roster, Store, Thought}
  alias TalesForge.Game.{PlayPanel, Sessions}
  alias TalesForge.World.Schemas.Scene
  alias TalesForgeWeb.PlayLive.SceneImage

  setup %{conn: conn} do
    prev = Application.get_env(:ex_tales_forge, :visuals_images_dir)

    on_exit(fn ->
      if prev,
        do: Application.put_env(:ex_tales_forge, :visuals_images_dir, prev),
        else: Application.delete_env(:ex_tales_forge, :visuals_images_dir)
    end)

    {:ok, conn: log_in_admin(conn)}
  end

  defp write_asset!(dir, segments) do
    path = Path.join([dir | segments])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "RIFF\0\0\0\0WEBP")
    path
  end

  @tag :tmp_dir
  test "PlayLive renders place shot and character portraits when files exist", %{
    conn: conn,
    tmp_dir: dir
  } do
    Application.put_env(:ex_tales_forge, :visuals_images_dir, dir)
    write_asset!(dir, ["places", "tin_valley", "valley_inn.webp"])
    write_asset!(dir, ["characters", "tin_valley", "elin_harrow_portrait.webp"])

    {:ok, session} =
      Sessions.create_session(%{name: "Visuals Present", adventure_id: "tin_valley"})

    {:ok, _view, html} = live(conn, ~p"/play/#{session.id}")

    assert html =~ ~s(src="/images/places/tin_valley/valley_inn.webp")
    assert html =~ ~s(src="/images/characters/tin_valley/elin_harrow_portrait.webp")
  end

  @tag :tmp_dir
  test "PlayLive keeps scene placeholder and initials when files are absent", %{
    conn: conn,
    tmp_dir: dir
  } do
    Application.put_env(:ex_tales_forge, :visuals_images_dir, dir)

    {:ok, session} =
      Sessions.create_session(%{name: "Visuals Absent", adventure_id: "tin_valley"})

    {:ok, _view, html} = live(conn, ~p"/play/#{session.id}")

    refute html =~ "/images/places/tin_valley/"
    refute html =~ "/images/characters/tin_valley/"
    assert html =~ "Scene"
    assert html =~ "data-ms-avatar"
  end

  @tag :tmp_dir
  test "SceneImage.current resolves place shots for existing sessions and after move", %{
    tmp_dir: dir
  } do
    Application.put_env(:ex_tales_forge, :visuals_images_dir, dir)
    write_asset!(dir, ["places", "tin_valley", "valley_inn.jpg"])
    write_asset!(dir, ["places", "tin_valley", "tin_valley_village.webp"])

    session = %{
      world_state: %{"adventure_id" => "tin_valley", "location_id" => "valley_inn"},
      scenes: [%Scene{location_id: "valley_inn", image_url: nil}]
    }

    assert SceneImage.current(session) == "/images/places/tin_valley/valley_inn.jpg"

    moved = %{
      session
      | world_state: %{"adventure_id" => "tin_valley", "location_id" => "tin_valley_village"}
    }

    assert SceneImage.current(moved) == "/images/places/tin_valley/tin_valley_village.webp"

    unknown = %{
      session
      | world_state: %{"adventure_id" => "tin_valley", "location_id" => "nowhere_place"}
    }

    assert SceneImage.current(unknown) == nil
  end

  @tag :tmp_dir
  test "PlayPanel, Roster, and Thought resolve character portraits by convention", %{
    tmp_dir: dir
  } do
    Application.put_env(:ex_tales_forge, :visuals_images_dir, dir)
    write_asset!(dir, ["characters", "tin_valley", "elin_harrow_portrait.webp"])

    # Roster.cast_member/3
    person = %Person{
      npc_id: "elin_harrow",
      personality: %{"name" => "Elin Harrow", "role" => "recruiter"},
      runtime_state: %{"location_id" => "valley_inn", "mood" => "watchful"}
    }

    member = Roster.cast_member(person, nil, "tin_valley")

    assert member.extra["portrait_url"] ==
             "/images/characters/tin_valley/elin_harrow_portrait.webp"

    # PlayPanel.present_npcs/3
    world = %{
      "adventure_id" => "tin_valley",
      "location_id" => "valley_inn",
      "present_npcs" => ["elin_harrow", "innkeep"]
    }

    people = PlayPanel.present_npcs(world, %{}, %{})
    elin = Enum.find(people, &(&1.id == "elin_harrow"))
    innkeep = Enum.find(people, &(&1.id == "innkeep"))
    assert elin.portrait_url == "/images/characters/tin_valley/elin_harrow_portrait.webp"
    assert innkeep.portrait_url == nil

    # Thought.for_turn/1
    {:ok, session} =
      Sessions.create_session(%{name: "Thought Portrait", adventure_id: "tin_valley"})

    chars = Store.list_for_session(session.id)
    pc = Enum.find(chars, &(&1.controller != "gm"))
    elin_row = Enum.find(chars, &(&1.slug == "elin_harrow"))

    {:ok, _} =
      Store.add_memory(pc, %{
        kind: "memory",
        tier: "long",
        text: "steady: offered honest coin at the table",
        about: [elin_row.slug],
        weight: 1.0,
        tick: 3
      })

    moment = %Moment{
      session_id: session.id,
      actor: get_in(session.world_state, ["character", "id"]),
      events: [],
      world: %{
        "adventure_id" => "tin_valley",
        "location_id" => "valley_inn",
        "present_npcs" => ["elin_harrow"]
      },
      turn_number: 1
    }

    thought = Thought.for_turn(moment)
    assert thought["about_portrait"] == "/images/characters/tin_valley/elin_harrow_portrait.webp"
  end
end
