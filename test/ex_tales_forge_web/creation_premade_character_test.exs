defmodule TalesForgeWeb.CreationPremadeCharacterTest do
  # Issue #1268: the creation page offers the adventure's pre-made player character.
  # async: false - CreationGmStub keeps its script and pid in global state, which is not async-safe
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.AdventureIds
  alias TalesForge.Characters.Creation.Conversation.LLMAdapter
  alias TalesForge.CreationGmStub
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Adventures

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp premade, do: AdventureIds.adventure().player_character

  defp open(conn, adventure) do
    {:ok, view, html} = live(conn, "/new/#{adventure}")
    {view, html}
  end

  test "Play as the pre-made player character starts the game with its id and portrait", %{
    conn: conn
  } do
    pc = premade()
    {view, html} = open(conn, "tin_valley")
    assert html =~ "Play as #{pc["name"]}"

    view |> element("#creation-play-as-prologue-button") |> render_click()
    {path, _flash} = await_play(view)
    assert "/play/" <> id = path

    session = Sessions.get_session!(id)
    assert session.world_state["character"]["id"] == pc["id"]
    assert session.world_state["character"]["name"] == pc["name"]
    assert session.world_state["character"]["stats"] == pc["stats"]

    assert Enum.map(session.world_state["character"]["inventory"], & &1["id"]) ==
             Enum.map(pc["inventory"], & &1["id"])

    {:ok, play, _html} = live(conn, path)
    tab = play |> element("#play-sheet-panel-character") |> render()

    assert tab =~
             ~r/<img[^>]*src="\/images\/characters\/tin_valley\/#{pc["id"]}_portrait\.webp"[^>]*>/
  end

  test "the creation GM system prompt names the pre-made player character and lets the player use it",
       %{conn: conn} do
    CreationGmStub.install([CreationGmStub.say()])
    pc = premade()
    {view, _html} = open(conn, "tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    view |> form("#creation-form", %{"line" => "A dwarf warrior."}) |> render_submit()
    render_async(view)

    assert_received {:creation_gm_request, request}
    [system | _] = LLMAdapter.messages(request)

    assert system.content =~ pc["name"]
    assert system.content =~ "The player may play as #{pc["name"]} or use that name."
  end

  test "a custom character with another name starts as today, with no broken portrait", %{
    conn: conn
  } do
    {view, _html} = open(conn, "tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()

    for line <- [
          "A dwarf man, a warrior who was a miner.",
          "I am Senn, a hard hand off the west road."
        ] do
      view |> form("#creation-form", %{"line" => line}) |> render_submit()
      render_async(view)
    end

    path = begin_the_tale(view)
    assert "/play/" <> id = path
    sheet = Sessions.get_session!(id).world_state["character"]
    assert sheet["name"] == "Senn"
    assert sheet["id"] == "pc_senn"

    {:ok, play, _html} = live(conn, path)
    tab = play |> element("#play-sheet-panel-character") |> render()
    assert tab =~ "Senn"
    refute tab =~ "player-character-portrait"
    refute tab =~ ~r/<img[^>]*_portrait/
  end

  test "an adventure with no pre-made player character shows no Play as choice", %{conn: conn} do
    root = Adventures.root()
    copy = Path.join(root, "plain_valley")
    File.cp_r!(Path.join(root, "tin_valley"), copy)
    File.rm_rf!(Path.join(copy, "characters"))
    previous = Application.fetch_env!(:ex_tales_forge, Adventures)

    on_exit(fn ->
      Application.put_env(:ex_tales_forge, Adventures, previous)
      File.rm_rf!(copy)
    end)

    Application.put_env(
      :ex_tales_forge,
      Adventures,
      Keyword.put(previous, :offered, ["tin_valley", "plain_valley"])
    )

    {_view, html} = open(conn, "plain_valley")
    refute html =~ "Play as"
    refute html =~ "play_as_premade"
  end
end
