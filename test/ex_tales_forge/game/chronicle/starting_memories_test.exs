defmodule TalesForge.Game.Chronicle.StartingMemoriesTest do
  @moduledoc """
  Issue #1108: the player character starts with the memories of the pack.
  The pack reads them, the chronicle books one fact for each, the GM gets
  them every turn, and the Character tab lists them.
  """
  use TalesForge.DataCase, async: false

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Context
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Pack
  alias TalesForgeWeb.PlayComponents

  @titles [
    "The job & terms",
    "Elin Harrow",
    "Ness Corrow",
    "Aldo of Brennick",
    "Old Rook",
    "Who we're meeting"
  ]

  defp tin_valley(memories \\ nil) do
    {:ok, session} = Sessions.create_session(%{name: "Memories", adventure_id: "tin_valley"})
    clear_chronicle!(session.id)
    if memories, do: put_stored_world!(session.id, "starting_memories", memories)
    _started = Chronicle.run(session.id, :start)
    Sessions.get_session!(session.id)
  end

  defp memory_facts(session), do: session.id |> Chronicle.load() |> Facts.facts("memory")

  test "the Tin Valley pack reads the six memories" do
    memories = Pack.materialize("tin_valley")["starting_memories"]
    assert Enum.map(memories, & &1["title"]) == @titles
    assert hd(memories)["text"] =~ "Drover's Rest in Ferrow"
  end

  test "the start books one memory fact for each memory" do
    session = tin_valley()
    facts = memory_facts(session)
    assert Enum.map(facts, & &1["title"]) == @titles
    assert Enum.all?(facts, &is_binary(&1["who"]))
  end

  test "a session with no memories books no memory fact" do
    session = tin_valley([])
    assert memory_facts(session) == []
  end

  test "the GM prompt has the memories" do
    sheet = Context.character_sheet(tin_valley().world_state)
    assert sheet =~ "## Starting memories"
    assert sheet =~ "- Old Rook: Weathered teamster"
    refute Context.character_sheet(%{"character" => %{}}) =~ "Starting memories"
  end

  test "the Character tab lists the memories" do
    memories = [%{"title" => "Old Rook", "text" => "Knows every bend of the road."}]
    html = render_component(&PlayComponents.state_panel/1, character: %{}, memories: memories)
    assert html =~ ~s(id="character-memories")
    assert html =~ "Old Rook"
    assert html =~ "Knows every bend of the road."
    refute render_component(&PlayComponents.state_panel/1, character: %{}) =~ "character-memories"
  end
end
