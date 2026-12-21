defmodule TalesForge.Characters.Creation.KitTest do
  @moduledoc """
  The item catalogue and the starting kits (`docs/decisions.md`, 2026-12-05):
  the shared basics plus one kit per class, the catalogue values, the shop
  prices it must not change, and the items the player's own Carry text adds.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.{Begin, Conversation, Kit, Parts}
  alias TalesForge.Characters.Creation.Parts.Part

  @adventure "tin_valley"
  @basics ~w(travel_cloak waterskin trail_rations flint_and_steel bedroll)

  defp sheet(class) do
    {:ok, draft} = CC.choose_class(CC.new(@adventure, seed_key: "kit-#{class}"), class)
    {:ok, draft} = CC.set_name(draft, "Ada Brook")
    {:ok, sheet} = CC.finalize(draft)
    sheet
  end

  defp ids(sheet), do: Enum.map(sheet["inventory"], &{&1["id"], &1["quantity"]})
  defp value(items), do: Enum.sum(Enum.map(items, &(&1["copper_value"] * &1["quantity"])))
  defp class_items(sheet), do: Enum.drop(sheet["inventory"], length(@basics))

  test "each class begins with the basics and its own kit" do
    for {class, kit} <- [
          {"none", [{"rope_coil", 1}, {"lamp_oil", 1}, {"lantern", 1}, {"miners_pick", 1}]},
          {"warrior", [{"short_sword", 1}]},
          {"thief", [{"lockpicks", 1}, {"hunting_knife", 1}]},
          {"ranger", [{"short_bow", 1}, {"quiver_arrows", 1}, {"hunting_knife", 1}]},
          {"priest", [{"holy_symbol", 1}, {"poultice", 5}]},
          {"scholar", [{"writing_kit", 1}, {"lantern", 1}]},
          {"herbalist", [{"herbal_kit", 1}, {"poultice", 4}]}
        ] do
      assert ids(sheet(class)) == Enum.map(@basics, &{&1, 1}) ++ kit, class
    end
  end

  test "the basics are 78c, the class kits 50c to 67c, and every item has its catalogue value" do
    catalogue = Map.new(Kit.catalogue(), &{&1["id"], &1})

    totals =
      for class <- ~w(none warrior thief ranger priest scholar herbalist) do
        s = sheet(class)

        for item <- s["inventory"] do
          assert item["copper_value"] == catalogue[item["id"]]["copper_value"]
          assert item["name"] == catalogue[item["id"]]["name"]
        end

        assert value(Enum.take(s["inventory"], length(@basics))) == 78
        value(class_items(s))
      end

    assert totals == [56, 60, 50, 67, 50, 55, 51]
    assert Enum.max(totals) - Enum.min(totals) == 17
  end

  test "the catalogue keeps every shop price, and every stock id is in it" do
    catalogue = Map.new(Kit.catalogue(), &{&1["id"], &1["copper_value"]})

    stock =
      for path <- Path.wildcard(Path.join(:code.priv_dir(:ex_tales_forge), "**/*.json")),
          row <- rows(Jason.decode!(File.read!(path))),
          do: {row["id"], row["price_copper"]}

    assert Enum.sort(Enum.uniq(stock)) == [
             {"ale_mug", 2},
             {"bread_cheese", 2},
             {"common_wine", 15},
             {"hunting_knife", 15},
             {"lamp_oil", 3},
             {"lantern", 25},
             {"poultice", 4},
             {"room_night", 30},
             {"rope_coil", 8},
             {"short_sword", 60},
             {"spearhead", 20},
             {"stew_bowl", 5}
           ]

    for {id, price} <- stock, do: assert(catalogue[id] == price, id)
  end

  test "at Begin, the player's own Carry adds a named catalogue item once; a kit item is not doubled" do
    parts =
      Parts.put_all(
        %{},
        [
          {"people", "dwarf", nil},
          {"class", "warrior", nil},
          {"origin", "smith", nil},
          {"name", "Brin Ashby", nil},
          {"sex", "female", nil},
          {"carry", "A short sword at the hip, a hunting knife, and a pale face.", nil}
        ],
        :player
      )

    draft = %{
      CC.new(@adventure, seed_key: "kit-begin")
      | conversation: Conversation.new(@adventure),
        parts: parts
    }

    {:ok, character} = Begin.Character.build(draft)

    assert ids(character) -- Enum.map(@basics, &{&1, 1}) == [
             {"short_sword", 1},
             {"hunting_knife", 1}
           ]
  end

  test "at Begin, a ready draft with no conversation makes a character with an empty transcript" do
    parts =
      Parts.put_all(
        %{},
        [
          {"people", "dwarf", nil},
          {"class", "warrior", nil},
          {"origin", "smith", nil},
          {"name", "Brin Ashby", nil},
          {"sex", "female", nil}
        ],
        :player
      )

    draft = %{CC.new(@adventure, seed_key: "kit-begin-no-talk") | conversation: nil, parts: parts}

    assert {:ok, %{"name" => "Brin Ashby", "transcript" => []}} = Begin.Character.build(draft)
  end

  test "Carry the GM or the fill wrote adds nothing, and unknown words add nothing" do
    kit = %{"inventory" => Kit.inventory(CC.rules(@adventure)["creation"], "warrior")}

    gm = %{"carry" => %Part{value: "Lockpicks in a boot and a lantern.", set_by: :gm}}
    assert Kit.with_carry(kit, gm) == kit

    own = %{"carry" => %Part{value: "A warhammer and a pale, calm look.", set_by: :player}}
    assert Kit.with_carry(kit, own) == kit

    named = %{"carry" => %Part{value: "Lockpicks in a boot.", set_by: :tweak}}

    assert List.last(Kit.with_carry(kit, named)["inventory"]) ==
             %{"id" => "lockpicks", "name" => "lockpicks", "quantity" => 1, "copper_value" => 35}
  end

  test "starting coins stay the standing purse" do
    assert sheet("ranger")["coins"] == sheet("scholar")["coins"]
  end

  defp rows(%{"price_copper" => _} = row), do: [row]
  defp rows(%{} = map), do: Enum.flat_map(Map.values(map), &rows/1)
  defp rows(list) when is_list(list), do: Enum.flat_map(list, &rows/1)
  defp rows(_other), do: []
end
