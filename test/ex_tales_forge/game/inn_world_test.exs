defmodule TalesForge.Game.InnWorldTest do
  @moduledoc """
  The inn world: the places and people around the Valley Inn (ex-tales-forge
  `docs/design-tin-valley-world.md`), loaded as a pack extension for every new
  Tin Valley session (and not for a session made before the feature existed).
  """
  use TalesForge.DataCase, async: false
  alias TalesForge.Characters.People

  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.World.Features
  alias TalesForge.World.Pack

  doctest TalesForge.World.Features

  @new_places ~w(herb_cottage inn_yard old_adit smithy west_road)
  @new_people ~w(drover herb_wife smith stable_lad)
  @scene_one ~w(guild_man guild_man_2 lem_drury marit_harrow wil_carrow)

  setup do
    previous = System.get_env("HIERARCHICAL_LOCATIONS")

    on_exit(fn ->
      if previous,
        do: System.put_env("HIERARCHICAL_LOCATIONS", previous),
        else: System.delete_env("HIERARCHICAL_LOCATIONS")
    end)

    # These tests read the world without the place tree (default on).
    System.put_env("HIERARCHICAL_LOCATIONS", "off")
    :ok
  end

  describe "Features" do
    test "new sessions always get the inn world and the antagonist" do
      assert Features.for_new_session() == ["inn_world", "antagonist"]
    end

    test "hierarchical locations are on by default; HIERARCHICAL_LOCATIONS=off turns them off" do
      System.delete_env("HIERARCHICAL_LOCATIONS")
      assert Features.for_new_session() == ["inn_world", "antagonist", "hierarchical_locations"]

      System.put_env("HIERARCHICAL_LOCATIONS", "off")
      assert Features.for_new_session() == ["inn_world", "antagonist"]
    end

    test "on?/2 reads the session's features" do
      assert Features.on?(%{"features" => ["inn_world"]}, "inn_world")
      refute Features.on?(%{}, "inn_world")
    end
  end

  describe "the pack extension" do
    test "adds five places, joined both ways to the base map" do
      base = Pack.load("tin_valley")
      pack = Pack.load("tin_valley", ["inn_world"])

      assert map_size(base.locations) == 5

      assert pack.locations |> Map.keys() |> Enum.sort() ==
               Enum.sort(Map.keys(base.locations) ++ @new_places)

      for {id, loc} <- pack.locations, exit_id <- loc["exits"] do
        assert id in pack.locations[exit_id]["exits"], "#{exit_id} has no way back to #{id}"
      end

      assert "inn_yard" in pack.locations["valley_inn"]["exits"]
      assert "west_road" in pack.locations["market_square"]["exits"]
    end

    test "adds four people at the new places, each with hooks" do
      pack = Pack.load("tin_valley", ["inn_world"])
      people = Map.new(pack.npcs, &{&1["id"], &1})

      for id <- @new_people do
        assert %{"default_location_id" => loc, "hooks" => [_ | _]} = people[id]
        assert Map.has_key?(pack.locations, loc)
      end
    end

    test "every activity has a hook (trade, crafts, chores, sneak, lore, healing, a bounty)" do
      hooks =
        Pack.load("tin_valley", ["inn_world"]).npcs
        |> Enum.flat_map(&List.wrap(&1["hooks"]))
        |> Enum.map(& &1["text"])
        |> Enum.join("\n")

      for word <- [
            "sells",
            "bellows",
            "muck out",
            "back ways",
            "old stories",
            "stitches",
            "will pay"
          ] do
        assert hooks =~ word, "no hook mentions #{inspect(word)}"
      end
    end
  end

  describe "location blurbs" do
    test "are the first paragraph under the heading" do
      assert Pack.load("tin_valley").locations["valley_inn"]["blurb"] =~ "A timber inn"
    end
  end

  describe "sessions" do
    test "a new session records the feature and seeds the new people" do
      {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})

      assert session.world_state["features"] == ["inn_world", "antagonist"]
      assert Map.has_key?(session.world_state["locations"], "inn_yard")

      npc_ids = session.id |> People.list() |> Enum.map(& &1.npc_id) |> Enum.sort()

      assert npc_ids ==
               Enum.sort(
                 ~w(guild_steward innkeep prospector cobb pip rusk) ++ @scene_one ++ @new_people
               )
    end

    test "a session made before the feature existed (no features key) keeps the base world" do
      old = TalesForge.LegacySession.create([])

      refute Map.has_key?(old.world_state, "features")
      assert map_size(old.world_state["locations"]) == 5
      assert length(People.list(old.id)) == 8

      assert {:ok, _} = Sessions.submit_message(old.id, "I walk out to the inn yard.")
      world = Repo.get!(GameSession, old.id).world_state
      refute world["location_id"] == "inn_yard"
      refute Map.has_key?(world, "features")
    end

    test "walking into the yard finds Tam and Mags there, and Brenna stays at the inn" do
      {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})

      me = TalesForge.Game.Chronicle.Cast.player(session.id)
      assert %{outcome: {:ok, _}} = TalesForge.Game.slash_command(session.id, me, "/go inn yard")

      world = Repo.get!(GameSession, session.id).world_state
      assert world["location_id"] == "inn_yard"
      assert Enum.sort(world["present_npcs"]) == ["drover", "stable_lad"]
    end
  end
end
