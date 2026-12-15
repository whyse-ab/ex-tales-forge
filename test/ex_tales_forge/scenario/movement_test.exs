defmodule TalesForge.Scenario.MovementTest do
  @moduledoc "Moving with /go as a script of typed commands (#946, decision 0037)."
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.Scenario

  # A place with no exit and no way to it from the valley.
  @vault %{"fact" => "place", "id" => "sunken_vault", "name" => "Sunken vault", "exits" => []}

  # One item on the ground of each place, so /look shows where the actor is.
  @ground [
    %{"fact" => "thing", "id" => "scenario_bell", "name" => "scenario bell", "kind" => "item"},
    %{"fact" => "thing", "id" => "scenario_mug", "name" => "scenario mug", "kind" => "item"},
    %{
      "fact" => "at",
      "thing" => "scenario_bell",
      "place" => "ground",
      "in" => "market_square",
      "quantity" => 1
    },
    %{
      "fact" => "at",
      "thing" => "scenario_mug",
      "place" => "ground",
      "in" => "valley_inn",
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
      %{"fact" => "move", "who" => me, "from" => "valley_inn", "to" => "market_square"},
      %{"fact" => "at", "thing" => me, "place" => "market_square"}
    ])

    assert %{"ticks" => ticks} =
             Enum.find(Scenario.last(s).booked, &(&1.payload["fact"] == "move")).payload

    assert is_integer(ticks)
    assert_tick(s, 1)
    assert place(s, :actor) == "market_square"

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
          {"/go dragon", "there's no dragon you know of"},
          {"/go hearth", "you see no hearth to go to from here"}
        ] do
      s = play(s, [input])
      assert_refused(s, reason)
      assert place(s, :actor) == "valley_inn"
      assert world(s) == world
    end

    s = s |> seed([@vault]) |> play(["/go sunken vault"])
    assert_refused(s, "there is no way to Sunken vault from here")
    assert place(s, :actor) == "valley_inn"
    assert world(s) == world

    s = play(s, ["/go"])
    assert_clarify(s, %{verb: "go", argument: :place, problem: :missing})
    assert world(s) == world
  end

  test "/go out leaves the inn for Market Square" do
    s = new(:tin_valley) |> play(["/go out"])
    assert_reply(s, "You go to Market Square.")
    assert place(s, :actor) == "market_square"
  end

  test "a character who moved can buy from a person at the new place" do
    s = new(:tin_valley) |> play(["/go inn yard", "/buy coil of rope from mags ferrow"])
    assert_reply(s, "You buy the Coil of rope from Mags Ferrow for 8 copper.")
    assert_holds(s, :actor, [{"rope_coil", 1}])
    assert_purse(s, :actor, 1092)
  end
end
