defmodule TalesForge.World.PackTest do
  use TalesForge.DataCase, async: true

  alias TalesForge.Characters.People

  alias TalesForge.Characters.Roster
  alias TalesForge.Game.Chronicle.Appearance
  alias TalesForge.Game.Sessions
  alias TalesForge.Items
  alias TalesForge.Repo
  alias TalesForge.World.Crossroads
  alias TalesForge.World.Fronts
  alias TalesForge.World.Fronts.Play, as: FrontDefs
  alias TalesForge.World.Pack
  alias TalesForge.World.Schemas.FrontInstance

  defp create_tin_valley_session do
    Sessions.create_session(%{name: "Tin Valley", adventure_id: "tin_valley"})
  end

  describe "Pack.load/1 tin_valley" do
    test "reads explicit cue: on every Tin Valley NPC, and gives Brask woman wording (#1142)" do
      pack = Pack.load("tin_valley", ~w(inn_world))
      by_id = Map.new(pack.npcs, &{&1["id"], &1})

      for npc <- pack.npcs do
        assert is_binary(npc["cue"]) and String.trim(npc["cue"]) != "",
               "missing cue on #{npc["id"]}"
      end

      assert by_id["marit_harrow"]["cue"] == "Straight-backed headwoman"
      assert by_id["smith"]["appearance"] =~ ~r/\bwoman\b/i
    end

    test "reads appearance: and appearances: from a place file, and the item appearance (#1022)" do
      inn = Pack.load("tin_valley").locations["valley_inn"]

      assert inn["appearance"] =~ "A smoky common room"

      assert "bar counter: a worn bar lined with mugs, with a steaming stew pot behind it" in inn[
               "appearances"
             ]

      assert Appearance.named(inn["appearances"], "hearth") =~ "a wide stone hearth"

      ale = Enum.find(TalesForge.Items.catalogue(), &(&1["id"] == "ale_mug"))
      assert ale["appearance"] == "a foaming mug of ale"
    end

    test "loads connected graph, pack NPCs, and two fronts" do
      pack = Pack.load("tin_valley")

      assert pack.adventure_id == "tin_valley"
      assert pack.starting_location_id == "valley_inn"

      assert pack.initial_present_npc_ids ==
               ~w(innkeep marit_harrow elin_harrow ness_corrow aldo_of_brennick)

      assert Map.has_key?(pack.locations, "valley_inn")
      assert pack.locations["valley_inn"]["parent"] == "tin_valley_village"
      assert "mine_workings" in pack.locations["market_square"]["exits"]

      npc_ids = Enum.map(pack.npcs, & &1["id"]) |> Enum.sort()

      assert npc_ids ==
               ~w(aldo_of_brennick elin_harrow guild_steward innkeep jessop_wray lem_drury) ++
                 ~w(marit_harrow ness_corrow old_rook prospector wil_carrow)

      by_npc = Map.new(pack.npcs, &{&1["id"], &1})

      assert get_in(by_npc["innkeep"], ["motivations", "current_concern", "focus"]) =~
               "hills are restless"

      assert get_in(by_npc["guild_steward"], ["motivations", "current_concern", "focus"]) =~
               "stall the wagons"

      assert get_in(by_npc["guild_steward"], ["resources", "coin"]) == 12

      assert get_in(by_npc["guild_steward"], [
               "motivations",
               "personality_traits",
               "agreeableness"
             ]) ==
               2

      assert get_in(by_npc["guild_steward"], ["rules"]) != []
      assert get_in(by_npc["guild_steward"], ["moves", "hire_extra", "wage"]) == 5
      assert by_npc["guild_steward"]["name"] == "Osric Vane"

      assert get_in(by_npc["prospector"], ["motivations", "current_concern", "focus"]) =~
               "angry deep drift"

      assert get_in(by_npc["prospector"], ["motivations", "personality_traits", "agreeableness"]) ==
               6

      refute get_in(by_npc["prospector"], ["moves", "hire_extra"])
      assert get_in(by_npc["prospector"], ["rules"]) in [nil, []]

      assert get_in(by_npc["innkeep"], ["motivations", "primary_need"]) =~
               "warm heart of the valley"

      ale =
        by_npc["innkeep"]
        |> Map.get("stock", [])
        |> Enum.find(&(&1["id"] == "ale_mug"))

      assert ale["price_copper"] == 2
      # Skills are derived at seeding (Characters.Defaults); the pack holds the
      # derive inputs plus the authored overrides only.
      assert by_npc["innkeep"]["derive"]["occupation"] == "innkeep"
      refute Map.has_key?(by_npc["innkeep"], "skills")
      assert by_npc["innkeep"]["fee_copper"] == 50
      assert by_npc["guild_steward"]["skills"] == %{"persuasion" => 9}
      assert by_npc["guild_steward"]["fee_copper"] == 80
      assert by_npc["prospector"]["skills"] == %{"climbing" => 9, "melee_combat" => 8}
      assert by_npc["prospector"]["fee_copper"] == 50

      guild = Enum.find(pack.fronts, &(&1["id"] == "miners_guild"))
      assert guild["identity"] =~ "You are the Miners Guild"
      assert guild["identity"] =~ "Killing a prospector"

      front_ids = Enum.map(pack.fronts, & &1["id"]) |> Enum.sort()
      assert front_ids == ["miners_guild", "thing_below"]

      statuses = Map.new(pack.fronts, &{&1["id"], &1["status"]})
      assert statuses["miners_guild"] == "live"
      assert statuses["thing_below"] == "dormant"
    end

    test "raises when adventure directory is missing" do
      assert_raise ArgumentError, ~r/missing/, fn ->
        Pack.load("does_not_exist_pack")
      end
    end
  end

  describe "World.Fronts.Play.validate!/1" do
    test "raises when portent spawns_front is missing (thing_below contract)" do
      fronts = [
        %{
          "id" => "miners_guild",
          "status" => "live",
          "portents" => [%{"id" => "they_dig_too_deep", "spawns_front" => "thing_below"}]
        }
      ]

      assert_raise ArgumentError, ~r/spawns_front/, fn ->
        FrontDefs.validate!(fronts)
      end
    end

    test "raises when an exit target is missing from locations" do
      pack = Pack.load("tin_valley")
      inn = Map.put(pack.locations["valley_inn"], "exits", ["no_such_place"])
      bad = Map.put(pack.locations, "valley_inn", inn)

      assert_raise ArgumentError, ~r/exit/, fn ->
        Pack.validate_graph!("valley_inn", bad)
      end
    end

    test "raises when a character carries an item id not in the catalogue, naming item and character" do
      player = Pack.load("tin_valley").player_character
      bad = Map.put(player, "inventory", [%{"id" => "no_such_relic", "quantity" => 1}])

      error =
        assert_raise ArgumentError, fn ->
          Pack.validate_player_character!(bad, "test_pack")
        end

      assert error.message =~ "no_such_relic"
      assert error.message =~ player["id"]
    end

    test "raises when a seller stocks an item id not in the catalogue, naming item and character" do
      seller =
        Pack.load("tin_valley").npcs
        |> Enum.find(&(is_list(&1["stock"]) and &1["stock"] != []))

      bad = Map.put(seller, "stock", [%{"id" => "no_such_brew", "quantity" => 1}])

      error =
        assert_raise ArgumentError, fn ->
          Items.validate_character!(bad, "test_pack NPC #{seller["id"]}")
        end

      assert error.message =~ "no_such_brew"
      assert error.message =~ seller["id"]
    end
  end

  describe "create_session tin_valley" do
    test "materializes start, Elara, pack NPCs, and front rows" do
      assert {:ok, session} = create_tin_valley_session()
      world = session.world_state

      assert session.name == "Tin Valley"
      assert world["adventure_id"] == "tin_valley"
      assert world["location_id"] == "valley_inn"
      assert world["character"]["location_id"] == "valley_inn"
      assert world["location_name"] == "Valley Inn"
      assert world["public_facts"] == []

      # The Osric hook lives only in Brenna's hook list (#899).
      assert world["situation_lines"] == [
               "It is the evening of your fourth day on the road. You have just come in from the cold behind Elin Harrow, with Ness Corrow and Aldo of Brennick."
             ]

      assert world["objective"] ==
               "See the widows' tin safe to Ferrow before the pass closes."

      assert world["locations"]["valley_inn"]["parent"] == "tin_valley_village"

      assert world["character"]["id"] == "elara_hald"
      assert world["character"]["name"] == "Elara Hald"

      assert world["character"]["stats"] == %{
               "STR" => 12,
               "DEX" => 13,
               "CON" => 12,
               "INT" => 13,
               "WIS" => 12,
               "CHA" => 13
             }

      assert Enum.map(world["character"]["inventory"], & &1["id"]) ==
               ~w(travel_cloak hunting_knife oilskin_tool_roll tally_book hemp_cord)

      assert world["character"]["skills"] == %{
               "persuasion" => 2,
               "insight" => 2,
               "stealth" => 2,
               "melee_combat" => 2,
               "lockpicking" => 1,
               "tactics" => 1
             }

      npc_ids = session.id |> People.list() |> Enum.map(& &1.npc_id)

      assert npc_ids ==
               ~w(agnes_pell aldo_of_brennick elias_crane elin_harrow guild_steward herb_wife ide_fenn) ++
                 ~w(innkeep jessop_wray lem_drury marit_harrow ness_corrow old_rook prospector smith) ++
                 ~w(wil_carrow)

      assert world["present_npcs"] ==
               ~w(aldo_of_brennick elin_harrow innkeep marit_harrow ness_corrow)

      brenna = People.get(session.id, "innkeep")
      osric = People.get(session.id, "guild_steward")
      caldern = People.get(session.id, "prospector")

      assert get_in(brenna.runtime_state, ["current_concern", "focus"]) =~ "hills are restless"
      assert get_in(osric.runtime_state, ["current_concern", "focus"]) =~ "stall the wagons"
      assert get_in(caldern.runtime_state, ["current_concern", "focus"]) =~ "angry deep drift"
      assert get_in(osric.personality, ["resources", "coin"]) == 12
      assert get_in(osric.runtime_state, ["resources", "coin"]) == 12
      assert get_in(osric.personality, ["rules"]) != []
      refute Fronts.get_instance(session.id, "guild_steward")

      assert get_in(brenna.personality, ["motivations", "current_concern", "focus"]) =~
               "hills are restless"

      assert brenna.personality["skills"] == %{
               "persuasion" => 8,
               "insight" => 8,
               "etiquette" => 4
             }

      assert brenna.personality["fee_copper"] == 50
      refute Map.has_key?(brenna.runtime_state, "skills")
      refute Map.has_key?(brenna.runtime_state, "fee_copper")

      assert osric.personality["skills"] == %{
               "persuasion" => 9,
               "insight" => 8,
               "etiquette" => 4,
               "intimidation" => 4
             }

      assert osric.personality["fee_copper"] == 80
      refute Map.has_key?(osric.runtime_state, "skills")
      refute Map.has_key?(osric.runtime_state, "fee_copper")

      assert caldern.personality["skills"] == %{
               "climbing" => 9,
               "survival" => 8,
               "melee_combat" => 8,
               "tracking" => 4
             }

      assert caldern.personality["fee_copper"] == 50
      refute Map.has_key?(caldern.runtime_state, "skills")
      refute Map.has_key?(caldern.runtime_state, "fee_copper")

      gm = Roster.format_gm_sections(session.id, ["innkeep"])
      refute gm =~ "fee_copper"
      refute gm =~ ~s("skills")

      assert People.get(session.id, "prospector").runtime_state["location_id"] ==
               "mine_workings"

      refute People.get(session.id, "miners_guild")
      refute Fronts.get_instance(session.id, "prospector")
      refute People.get(session.id, "marta_kellen")
      refute People.get(session.id, "worried_merchant")

      fronts = Fronts.list_all(session.id)
      by_id = Map.new(fronts, &{&1.front_id, &1})
      assert map_size(by_id) == 2
      assert by_id["miners_guild"].status == "live"
      assert by_id["thing_below"].status == "dormant"
      assert by_id["miners_guild"].runtime_state["clocks"]["delay_wagons"]["threshold"] == 8
      assert Enum.sort(world["live_fronts"]) == ["miners_guild"]

      ale =
        brenna.runtime_state
        |> Map.get("stock", [])
        |> Enum.find(&(&1["id"] == "ale_mug"))

      assert ale["price_copper"] == 2
      assert ale["quantity"] == 72
      assert brenna.runtime_state["coins"] == %{"gold" => 2}
    end
  end

  describe "create_session crossroads_ledger" do
    test "does not raise on dangling kings_road and seeds Marta and Henrik" do
      assert {:ok, session} = Sessions.create_session(%{})

      assert session.world_state["adventure_id"] == "crossroads_ledger"
      refute Map.has_key?(session.world_state, "objective")
      square = session.world_state["locations"]["crossroads_square"]
      assert square

      assert "kings_road" in (square["exits"] || Crossroads.location("crossroads_square")["exits"])

      assert People.get(session.id, "marta_kellen")
      assert People.get(session.id, "worried_merchant")
      assert Fronts.list_all(session.id) == []
    end
  end

  test "front_id is unique per session" do
    assert {:ok, session} = create_tin_valley_session()

    assert {:error, changeset} =
             %FrontInstance{}
             |> FrontInstance.changeset(%{
               game_session_id: session.id,
               front_id: "miners_guild",
               status: "live",
               definition: %{},
               runtime_state: %{}
             })
             |> Repo.insert()

    assert errors_on(changeset) != %{}
  end
end
