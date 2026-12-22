defmodule TalesForge.Game.Chronicle.StartingMemoriesTest do
  @moduledoc """
  Issue #1108: the player character starts with the memories of the
  adventure. The adventure reads them, the chronicle books one fact for each, the GM gets
  them every turn, and the Character tab lists them.
  """
  use TalesForge.DataCase, async: false

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Context
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Adventures
  alias TalesForge.World.Pack
  alias TalesForgeWeb.PlayComponents

  doctest TalesForge.World.Pack.Memories

  @titles [
    "The job & terms",
    "Elin Harrow",
    "Ness Corrow",
    "Aldo of Brennick",
    "Old Rook",
    "Who we're meeting"
  ]

  defp tin_valley(memories \\ nil) do
    {:ok, game} = Sessions.create_session(%{name: "Memories", adventure_id: "tin_valley"})
    clear_chronicle!(game.id)
    if memories, do: put_stored_world!(game.id, "starting_memories", memories)
    _started = Chronicle.run(game.id, :start)
    Sessions.get_session!(game.id)
  end

  defp memory_facts(game), do: game.id |> Chronicle.load() |> Facts.facts("memory")

  test "the Tin Valley adventure reads the six memories" do
    memories = Pack.materialize("tin_valley")["starting_memories"]
    assert Enum.map(memories, & &1["title"]) == @titles
    assert hd(memories)["text"] =~ "Drover's Rest in Ferrow"
  end

  test "an adventure with no starting_memories reads no memory" do
    id = "no_memories_#{System.unique_integer([:positive])}"
    dir = Path.join(Adventures.root(), id)
    File.cp_r!(Adventures.dir("tin_valley"), dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    md = Path.join(dir, "adventure.md")
    File.write!(md, String.replace(File.read!(md), ~r/^starting_memories:
(  - .*
)+/m, ""))

    refute File.read!(md) =~ "starting_memories"
    assert Pack.materialize(id)["starting_memories"] == []
  end

  test "the start books one memory fact for each memory" do
    game = tin_valley()
    facts = memory_facts(game)
    assert Enum.map(facts, & &1["title"]) == @titles
    assert Enum.all?(facts, &is_binary(&1["who"]))
  end

  test "a game with no memories books no memory fact" do
    game = tin_valley([])
    assert memory_facts(game) == []
  end

  test "the GM prompt has the memories" do
    context = Context.build_gm_context(tin_valley())
    sheet = Context.character_sheet(context.world_state, context.starting_memories)
    assert sheet =~ "## Starting memories"
    assert sheet =~ "- Old Rook: Weathered teamster"
    refute Context.character_sheet(%{"character" => %{}}) =~ "Starting memories"
    refute Context.character_sheet(context.world_state) =~ "Starting memories"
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
