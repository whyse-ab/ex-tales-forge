defmodule TalesForgeWeb.CreationPartsTest do
  @moduledoc """
  The part map in the creation flow (slices 1 and 2 of the v2 plan): the
  player's line sets parts before the GM speaks, the GM sees what is set, a GM
  reply never replaces a player's part, the table note and the paragraph read
  the parts (there is no agreement any more), and the tale begins from the
  parts. The canned stub GM; no model is called.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.Conversation.LLMAdapter
  alias TalesForge.CharacterCreation.{Parts, Turn}
  alias TalesForge.CharacterCreation.Parts.Part
  alias TalesForge.CharacterDrafts
  alias TalesForge.CreationGmStub
  alias TalesForge.Repo
  alias TalesForge.Schemas.GameCharacter

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp open(conn) do
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    view
  end

  defp say(view, text) do
    view |> form("#creation-form", %{"line" => text}) |> render_submit()
    render_async(view)
  end

  defp stat(view, stat) do
    html = view |> element("#sheet-stat-#{stat} .ms-sheet-stat-value") |> render()
    [_, value] = Regex.run(~r/>\s*([^<]*?)\s*</, html)
    value
  end

  @pair "Dwarf Warrior with a past as Miner would suit your grit; " <>
          "Dwarf Warrior with a past as Soldier would suit your hammer. Which?"

  test "Fredrik's loop: after \"ex-miner\" the next GM call sees the set parts and is asked for no list of choices",
       %{conn: conn} do
    CreationGmStub.install([
      Map.merge(CreationGmStub.say(@pair), %{"people" => "dwarf", "class" => "warrior"}),
      # The GM tries its own past again; the player's word stands.
      Map.merge(CreationGmStub.say(@pair), %{"origin" => "soldier"})
    ])

    view = open(conn)
    say(view, "surly dwarven ex-smith, warhammer warrior, passion for cooking")
    assert_received {:creation_gm_request, first}

    assert List.last(LLMAdapter.messages(first)).content =~
             "Ask only about what is not set, and offer no list of choices."

    say(view, "I think he should be an ex-miner")
    assert_received {:creation_gm_request, request}
    [system | _] = messages = LLMAdapter.messages(request)
    note = List.last(messages).content

    assert note =~ ~s{people dwarf (Dwarf, the player's words "dwarven")}
    assert note =~ "class warrior (Warrior)"
    assert note =~ ~s{origin miner (Miner, the player's words "ex-miner")}
    assert note =~ "Do not ask about these again."
    assert note =~ "People, class and origin are all set: ask for the name next."
    refute note =~ "Ask only about what is not set"

    assert system.content =~
             "Never ask about a part the table note lists as already set: it stands as it is. Never offer a list of choices."

    # The page holds the player's past and the numbers, not dashes.
    assert has_element?(view, "#part-origin-value", "Miner")
    assert stat(view, "STR") =~ ~r/^\d+$/

    {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")

    assert draft.parts["origin"] == %Part{
             value: "miner",
             set_by: :player,
             words: "ex-miner",
             turn: 2
           }

    assert draft.parts["people"].set_by == :player
  end

  test "the line sets its parts before the GM is asked" do
    CreationGmStub.install([])
    draft = CC.new("tin_valley")

    {:ok, draft} = Turn.said(draft, "I think he should be an ex-miner")

    refute_received {:creation_gm_request, _}
    assert Parts.value(draft.parts, "origin") == "miner"
  end

  test "the tale begins from the parts, with no agreement from the GM", %{conn: conn} do
    CreationGmStub.install([CreationGmStub.say("Anything else about Torv?")])

    view = open(conn)
    assert has_element?(view, "#creation-begin[disabled]")
    say(view, "A dwarf warrior, an ex-miner. His name is Torv.")

    assert has_element?(view, "#part-title", "Torv")
    assert has_element?(view, "#creation-begin:not([disabled])")
    assert has_element?(view, ~s(#part-story-value[data-empty="true"]))

    view |> element("#creation-begin") |> render_click()
    {"/play/" <> id, _flash} = assert_redirect(view)

    character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
    assert character.name == "Torv" and character.race == "dwarf"
    assert character.definition["creation"]["occupation"] == "miner"
  end

  test "with Jev, an off-canon past is read before the GM call: the nearest origin, the player's words kept",
       %{conn: conn} do
    endpoints = Application.get_env(:jev, :endpoints)
    on_exit(fn -> Application.put_env(:jev, :endpoints, endpoints) end)

    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )

    canon = TalesForge.Game.WorldCanon.load("tin_valley")
    laborer = :"c#{Enum.find_index(canon.origins, &(&1.id == "laborer"))}"
    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, origin: laborer, confidence: %{origin: 0.9}))
    CreationGmStub.install([CreationGmStub.say("And his name?")])

    view = open(conn)
    line = "surly dwarven ex-smith, warhammer warrior"
    say(view, line)

    assert_received {:creation_gm_request, request}

    note = List.last(LLMAdapter.messages(request)).content
    assert note =~ ~s{origin laborer (Laborer, the player's words "ex-smith")}
    refute note =~ ~s{the player's words "#{line}"}

    assert has_element?(view, "#part-origin-value", "Laborer")
    {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
    assert %Part{value: "laborer", set_by: :player, words: "ex-smith"} = draft.parts["origin"]
  end

  test "a raise in the Jev client reads nothing, and the GM is still asked", %{conn: conn} do
    endpoints = Application.get_env(:jev, :endpoints)
    on_exit(fn -> Application.put_env(:jev, :endpoints, endpoints) end)

    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )

    Req.Test.stub(Jev.HTTP, fn _conn -> raise "jev client blew up" end)
    CreationGmStub.install([CreationGmStub.say("Which past, then?")])

    view = open(conn)
    say(view, "surly dwarven ex-smith, warhammer warrior")

    assert_received {:creation_gm_request, _request}
    assert has_element?(view, ~s([data-ms-role="gm"]), "Which past, then?")
    refute has_element?(view, "#creation-thinking")
    {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
    assert Parts.value(draft.parts, "people") == "dwarf"
    assert Parts.value(draft.parts, "origin") == nil
  end

  test "after a wrong GM fill the table note and the paragraph read the parts, not the GM's reply",
       %{conn: conn} do
    CreationGmStub.install([
      # The GM fills in its own past over the player's "ex-miner".
      CreationGmStub.fill(%{
        "name" => "Torv",
        "people" => "dwarf",
        "class" => "warrior",
        "origin" => "soldier",
        "paragraph" => "Torv held a pike for the valley lord."
      }),
      CreationGmStub.fill(%{
        "name" => "Torv",
        "people" => "dwarf",
        "class" => "warrior",
        "paragraph" => nil
      })
    ])

    view = open(conn)
    say(view, "A dwarf warrior, an ex-miner.")
    assert_received {:creation_gm_request, _first}
    assert has_element?(view, "#part-origin-value", "Miner")
    assert has_element?(view, "#part-story-value", "Torv held a pike for the valley lord.")

    say(view, "He hums while he works.")
    assert_received {:creation_gm_request, second}
    refute Map.has_key?(second, :agreed)
    note = List.last(LLMAdapter.messages(second)).content

    assert note =~ "The core is set and the player may keep adding detail"

    assert note =~
             ~s{Already set: name Torv; people dwarf (Dwarf); class warrior (Warrior); origin miner (Miner, the player's words "ex-miner")}

    refute note =~ "origin soldier"
    assert note =~ ~s{paragraph "Torv held a pike for the valley lord."}

    {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
    assert %Part{value: "miner", set_by: :player} = draft.parts["origin"]

    assert %Part{value: "Torv held a pike for the valley lord.", set_by: :gm} =
             draft.parts["paragraph"]
  end
end
