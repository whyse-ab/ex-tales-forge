defmodule TalesForge.World.PlotDepthTest do
  use ExUnit.Case, async: true

  alias TalesForge.World.Features
  alias TalesForge.World.Pack
  alias TalesForge.World.PlotDepth

  @adventure %{
    starting_location_id: "hall",
    initial_present_npc_ids: ["ada"],
    locations: %{
      "hall" => %{
        "id" => "hall",
        "name" => "Hall",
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

  test "scores a deep place, a shallow dead end and an unreachable place" do
    places = @adventure |> PlotDepth.places() |> by_place()

    assert %{hops: 0, agenda: 2, collision?: true, pull: 1, pushback: 1, band: :deep} =
             places["hall"]

    assert %{hops: 1, dead_end?: true, agenda: 0, pushback: 0, band: :shallow} = places["cellar"]
    assert %{hops: 1, band: :medium} = places["gate"]
    assert %{hops: 1, agenda: 1, collision?: false, band: :medium} = places["yard"]
    assert %{hops: nil, unreachable?: true} = places["tower"]
  end

  test "sorts by hops and counts the summary" do
    places = PlotDepth.places(@adventure)

    assert Enum.map(places, & &1.place) == ["hall", "cellar", "gate", "yard", "tower"]

    assert PlotDepth.summary(places) == %{places: 5, unreachable: 1, dead_ends: 1, shallow: 1}
  end

  test "the Tin Valley routes reach every place and the Valley Inn is deep" do
    places = "tin_valley" |> Pack.load(Features.for_new_session()) |> PlotDepth.places()
    rank = %{shallow: 0, medium: 1, deep: 2}
    inn = Enum.find(places, &(&1.place == "valley_inn"))
    single = Enum.filter(places, &(length(&1.characters) == 1))

    assert PlotDepth.summary(places).unreachable == 0
    assert inn.band == :deep
    assert Enum.all?(single, &(rank[inn.band] >= rank[&1.band]))
  end
end
