defmodule TalesForge.World.PlotDepthTest do
  use ExUnit.Case, async: true

  alias TalesForge.World.Features
  alias TalesForge.World.Pack
  alias TalesForge.World.PlotDepth

  @adventure %{
    starting_location_id: "hall",
    initial_present_npc_ids: ["ada"],
    locations: %{
      "keep" => %{"id" => "keep", "name" => "Keep", "exits" => []},
      "hall" => %{
        "id" => "hall",
        "name" => "Hall",
        "parent" => "keep",
        "exits" => ["cellar", "gate", "yard"],
        "keeper" => "bo"
      },
      "gate" => %{"id" => "gate", "name" => "Gate", "exits" => ["hall", "yard"]},
      "yard" => %{"id" => "yard", "name" => "Yard", "exits" => ["hall", "gate"]},
      "cellar" => %{"id" => "cellar", "name" => "Cellar", "exits" => ["hall"]},
      "tower" => %{"id" => "tower", "name" => "Tower", "exits" => []}
    },
    npcs: [
      %{
        "id" => "ada",
        "name" => "Ada",
        "default_location_id" => "tower",
        "concerns" => [%{"text" => "Find the key"}],
        "hooks" => [%{"id" => "key", "text" => "She hid the key in the Tower."}]
      },
      %{
        "id" => "bo",
        "name" => "Bo",
        "concerns" => [%{"text" => "Keep the hall"}],
        "hooks" => []
      },
      %{
        "id" => "cy",
        "name" => "Cy",
        "default_location_id" => "yard",
        "concerns" => [%{"text" => "Sell eggs"}]
      }
    ],
    fronts: [
      %{
        "id" => "rats",
        "status" => "live",
        "triggers" => [%{"location_id" => "hall"}, %{"player_in" => ["gate"]}]
      },
      %{"id" => "ghost", "status" => "dormant", "triggers" => [%{"location_id" => "cellar"}]}
    ]
  }

  defp by_place(places), do: Map.new(places, &{&1.place, &1})

  test "scores a deep place, a shallow dead end, an enclosing place and an unreachable place" do
    places = @adventure |> PlotDepth.places() |> by_place()

    assert %{hops: 0, agenda: 2, collision?: true, pull: 1, pushback: 1, band: :deep} =
             places["hall"]

    assert %{hops: 1, dead_end?: true, enclosing?: false, agenda: 0, pushback: 0, band: :shallow} =
             places["cellar"]

    assert %{hops: 1, enclosing?: true, characters: [], agenda: 0, pushback: 0} = places["keep"]
    assert %{hops: 1, band: :medium} = places["gate"]
    assert %{hops: 1, agenda: 1, collision?: false, band: :medium} = places["yard"]
    assert %{hops: nil, unreachable?: true} = places["tower"]
  end

  test "excludes pure enclosing places from shallow count while counting empty playable places" do
    places = PlotDepth.places(@adventure)

    assert Enum.map(places, & &1.place) == ["hall", "cellar", "gate", "keep", "yard", "tower"]

    assert PlotDepth.summary(places) == %{places: 6, unreachable: 1, dead_ends: 2, shallow: 1}
  end

  test "an enclosing place with a character of its own is scored as a playable place" do
    adventure =
      update_in(@adventure, [:npcs], fn characters ->
        [
          %{"id" => "dan", "name" => "Dan", "default_location_id" => "keep", "concerns" => []}
          | characters
        ]
      end)

    places = adventure |> PlotDepth.places() |> by_place()

    assert %{enclosing?: false, characters: ["dan"], band: :shallow} = places["keep"]
    assert PlotDepth.summary(Map.values(places)).shallow == 2
  end

  test "the Tin Valley routes reach every place, Inn yard is deep, and Old mine tunnel holds Aldo's stash" do
    adventure = Pack.load("tin_valley", Features.for_new_session())
    places = PlotDepth.places(adventure)
    by_id = by_place(places)
    rank = %{shallow: 0, medium: 1, deep: 2}
    inn = by_id["valley_inn"]
    single = Enum.filter(places, &(length(&1.characters) == 1))

    assert PlotDepth.summary(places).unreachable == 0
    assert PlotDepth.summary(places).shallow == 0
    assert inn.band == :deep
    assert Enum.all?(single, &(rank[inn.band] >= rank[&1.band]))

    assert %{band: :deep, pull: pull, pushback: pushback} = by_id["inn_yard"]
    assert pull >= 4
    assert pushback >= 1

    assert by_id["tin_valley_village"].enclosing?
    assert by_id["tin_valley_region"].enclosing?

    assert %{name: "Old mine tunnel", characters: [], band: :medium} = by_id["old_adit"]

    old_mine_tunnel = adventure.locations["old_adit"]
    containers_text = Enum.join(old_mine_tunnel["containers"] || [], "\n")

    assert old_mine_tunnel["name"] == "Old mine tunnel"
    assert containers_text =~ "water_gate_pin"
    assert containers_text =~ "wagon_pin"
    assert containers_text =~ "guild_tally_slip"
  end
end
