defmodule TalesForge.Game.Rules.TravelTest do
  @moduledoc "Travel time from the place tree (board card 7aba0394, PR 2)."
  use TalesForge.DataCase, async: true

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Rules.Travel
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.World.Pack

  @start Ids.start_place_id()
  @square Ids.place_id_called("the square")
  @village Ids.parent_place_id()
  @region Ids.parent_place_id(@village)
  @mine Ids.place_id_called("the mine")
  @west_road Ids.place_id_called("west road")
  @old_adit Ids.place_id_called("old mine tunnel")

  doctest TalesForge.Game.Rules.Travel
  doctest TalesForge.World.Pack, only: [validate_positions!: 1, validate_tree!: 1]

  @tree ["inn_world"]

  defp world(features), do: Pack.materialize("tin_valley", features)

  describe "Tin Valley positions" do
    setup do: {:ok, w: Pack.materialize("tin_valley", @tree)}

    test "steps inside the village cost no tick", %{w: w} do
      for {a, b} <- [
            {"valley_inn", "market_square"},
            {"valley_inn", "tin_valley_village"},
            {"inn_yard", "smithy"}
          ],
          do: assert(Travel.ticks(w, a, b) == 0, "#{a} -> #{b}")
    end

    test "travel at region scale costs ticks by distance", %{w: w} do
      assert Travel.ticks(w, "market_square", "mine_workings") == 1
      assert Travel.ticks(w, "valley_inn", "west_road") == 1

      assert Travel.minutes(w, "valley_inn", "mine_workings") >
               Travel.minutes(w, "valley_inn", "west_road")
    end

    test "the pack gives numbers for at and cell_m", %{w: w} do
      assert w["locations"]["west_road"]["at"] == [1, 10]
      assert w["locations"]["west_road"]["cell_m"] == 200
      assert w["locations"]["tin_valley_region"]["scale"] == "region"
    end

    test "a place with no position keeps the old cost" do
      world = %{"locations" => %{"a" => %{}, "b" => %{}}}

      assert Travel.ticks(world, "a", "b") == nil
    end
  end

  describe "validate_positions!/1" do
    test "bad keys fail at load" do
      for {loc, msg} <- [
            {%{"parent" => "v", "at" => [1]}, ~r/at must be/},
            {%{"scale" => "planet"}, ~r/scale must be/},
            {%{"cell_m" => 0}, ~r/cell_m must be/}
          ] do
        assert_raise ArgumentError, msg, fn ->
          Pack.validate_positions!(%{"v" => %{}, "x" => loc})
        end
      end
    end
  end

  describe "a turn" do
    test "a short walk inside the village costs no tick" do
      {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})
      before = session.world_state["world_tick"]
      # A move is the typed command `/go <place>` (#947).
      me = TalesForge.Game.Chronicle.Cast.player(session.id)

      TalesForge.Game.slash_command(
        session.id,
        me,
        "/go #{String.downcase(Ids.place_name(@square))}"
      )

      world = Repo.get!(GameSession, session.id).world_state
      assert {world["location_id"], world["world_tick"] - before} == {@square, 0}
    end
  end

  describe "the Tin Valley place tree" do
    test "the place files hold the tree" do
      w = world(["inn_world"])
      parents = Map.new(w["locations"], fn {id, loc} -> {id, loc["parent"]} end)

      assert parents["valley_inn"] == "tin_valley_village"
      assert parents["tin_valley_village"] == "tin_valley_region"
      assert parents["tin_valley_region"] == nil
      assert parents["old_adit"] == "west_road"
      assert parents["inn_yard"] == "tin_valley_village"
    end

    test "the areas are places and link to their children" do
      w = world([])
      assert Map.has_key?(w["locations"], "tin_valley_village")
      assert Movement.exits(w, "valley_inn") == ["tin_valley_village"]
      assert "valley_inn" in Movement.exits(w, "tin_valley_village")
    end
  end

  describe "movement with the tree" do
    setup do: {:ok, w: world([])}

    test "leave uses the parent before the only exit", %{w: w} do
      assert Movement.way_out(w, @start) == @village
      assert Movement.way_out(w, @square) == @village
      assert Movement.way_out(w, @village) == @region
      assert Movement.way_out(w, @region) == nil
    end

    test "go in selects a child by name or the only child", %{w: w} do
      assert Movement.way_in(w, @village, "I go into the tavern") == @start
      assert Movement.way_in(w, @village, "I go inside") == nil
      assert Movement.way_in(world(@tree), @west_road, "I go in") == @old_adit
    end

    test "travel goes up the tree and down again within 3 steps", %{w: w} do
      assert Movement.route(w, @start, @mine) == {:ok, @mine}
      assert Movement.route(w, @start, @region) == {:ok, @region}
    end

    test "checkpoints still stop travel" do
      w = put_in(world(@tree), ["locations", @west_road, "checkpoint"], true)
      assert Movement.route(w, @region, @old_adit) == {:ok, @west_road}
    end

    test "the intent step reads go out, go in and go back to the village", %{w: w} do
      ctx = fn here ->
        %{"location_id" => here, "places" => w["locations"], "features" => w["features"]}
      end

      assert TalesForge.Game.Intent.resolve_move_target("the village", ctx.(@start)) ==
               {:ok, @village}

      assert TalesForge.Game.Intent.resolve_move_target("Valley Inn", ctx.(@region)) ==
               {:ok, @start}
    end

    test "Jev sees the parent in the place candidates", %{w: w} do
      ctx = %{
        "location_id" => @square,
        "places" => w["locations"],
        "features" => w["features"],
        "exits" => Movement.exits(w, @square),
        "exit_names" => %{@village => "Tin Valley village"}
      }

      texts = ctx |> TalesForge.AI.Jev.Intent.Read.candidates() |> Enum.map(& &1.text)
      assert "Tin Valley village (exit, in Tin Valley)" in texts
    end
  end

  describe "validate_tree!/1" do
    test "a missing parent fails" do
      assert_raise ArgumentError, ~r/parent "nowhere" missing/, fn ->
        Pack.validate_tree!(%{"inn" => %{"parent" => "nowhere"}})
      end
    end

    test "a loop fails" do
      assert_raise ArgumentError, ~r/loop/, fn ->
        Pack.validate_tree!(%{
          "a" => %{"parent" => "b"},
          "b" => %{"parent" => "c"},
          "c" => %{"parent" => "a"}
        })
      end
    end

    test "a chain of more than 5 places fails" do
      deep =
        for n <- 1..6,
            into: %{},
            do: {"p#{n}", if(n > 1, do: %{"parent" => "p#{n - 1}"}, else: %{})}

      assert_raise ArgumentError, ~r/more than 5/, fn -> Pack.validate_tree!(deep) end
      assert Pack.validate_tree!(Map.delete(deep, "p6")) == :ok
    end
  end
end
