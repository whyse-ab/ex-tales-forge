defmodule TalesForge.Scenario.MovementTest do
  @moduledoc "Moving with /go as a script of typed commands (#946, decision 0037)."
  use TalesForge.DataCase, async: true

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Scenario

  @start Ids.start_place_id()
  @square Ids.sibling_place_id()
  @village Ids.parent_place_id()
  @knife Ids.player_item_id("hunting knife")

  # A place with no exit and no way to it from the valley.
  @vault %{"fact" => "place", "id" => "sunken_vault", "name" => "Sunken vault", "exits" => []}

  # One item on the ground of each place, so /look shows where the actor is.
  @ground [
    %{"fact" => "thing", "id" => "scenario_bell", "name" => "scenario bell", "kind" => "item"},
    %{"fact" => "thing", "id" => "scenario_mug", "name" => "scenario mug", "kind" => "item"},
    %{
      "fact" => "at",
      "thing" => "scenario_bell",
      "place" => @square,
      "quantity" => 1
    },
    %{
      "fact" => "at",
      "thing" => "scenario_mug",
      "place" => @start,
      "quantity" => 1
    }
  ]

  test "/go market square from the Valley Inn books a move and an at fact" do
    s = new(:tin_valley) |> seed(@ground) |> play(["/look"])
    assert_reply(s, "scenario mug")
    refute last_reply(s) =~ "scenario bell"
    me = s.actor

    s = play(s, ["/go market square"])
    assert_reply(s, "You go to Market Square.")

    assert_booked(s, [
      %{"fact" => "move", "who" => me, "from" => @start, "to" => @square},
      %{"fact" => "at", "thing" => me, "place" => @square}
    ])

    assert %{"ticks" => ticks} =
             Enum.find(Scenario.last(s).booked, &(&1.payload["fact"] == "move")).payload

    assert is_integer(ticks)
    assert_tick(s, 1)
    assert place(s, :actor) == @square

    s = play(s, ["/look"])
    assert_reply(s, "scenario bell")
    refute last_reply(s) =~ "scenario mug"
    assert_no_booking(s)
  end

  defp last_reply(s), do: s |> Scenario.last() |> Map.fetch!(:outcome) |> elem(1)

  test "an unknown place, a place with no route and /go alone move nothing" do
    s = new(:tin_valley) |> play(["/look"])
    world = world(s)

    for {input, reason} <- [
          {"/go dragon", "there's no dragon you know of"}
        ] do
      s = play(s, [input])
      assert_refused(s, reason)
      assert place(s, :actor) == @start
      assert world(s) == world
    end

    s = s |> seed([@vault]) |> play(["/go sunken vault"])
    assert_refused(s, "there is no way to Sunken vault from here")
    assert place(s, :actor) == @start
    assert world(s) == world

    s = play(s, ["/go"])
    assert_clarify(s, %{verb: "go", argument: :place, problem: :missing})
    assert world(s) == world
  end

  test "/go out leaves the inn for Tin Valley village" do
    s = new(:tin_valley) |> play(["/go out"])
    assert_reply(s, "You go to Tin Valley village.")
    assert place(s, :actor) == @village
  end

  test "a character who moved can buy from a person at the new place" do
    s =
      new(:tin_valley)
      |> play(["/go market square", "/go forge", "/buy hunting knife from hilde brask"])

    assert_reply(s, "You buy the hunting knife from Hilde Brask for 1 silver 5 copper.")
    assert_holds(s, :actor, [{@knife, 2}])
    assert_purse(s, :actor, 1085)
  end
end
