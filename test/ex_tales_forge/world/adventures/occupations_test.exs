defmodule TalesForge.World.Adventures.OccupationsTest do
  @moduledoc "#1205: the adventure loader reads occupations.json and character aliases, and fails loudly on bad data."
  use ExUnit.Case, async: true

  alias TalesForge.World.Adventures
  alias TalesForge.World.Adventures.Occupations

  @fixture Path.expand("test/fixtures/occupations/neon_city")

  test "reads the occupations and aliases of priv/adventures/tin_valley/occupations.json" do
    data = Occupations.load("tin_valley")
    assert data.adventure_id == "tin_valley"
    assert "innkeeper" in data.creation["innkeep"]
    assert "labourer" in data.creation["laborer"]
    assert {"barkeep", "innkeep"} in data.address
    assert {"blacksmith", "smith"} in data.address
    assert {"steward", "guild_steward"} in data.address
    assert TalesForge.World.occupations("tin_valley") == data
  end

  test "every listed adventure pack has a valid occupations.json" do
    for %{id: id} <- Adventures.list(), do: assert(%Occupations{} = Occupations.load(id))
  end

  test "reads a synthetic non-fantasy pack, with character aliases by definition id" do
    data = Occupations.load_dir(@fixture)
    assert data.creation["netrunner"] == ["hacker", "decker"]
    assert {"broker", "fixer"} in data.address
    assert data.characters == %{"vex" => ["ghost of sector 7"]}
  end

  describe "fails loudly" do
    @tag :tmp_dir
    test "on a missing occupations.json", %{tmp_dir: dir} do
      assert_raise ArgumentError, ~r/occupations.json missing/, fn ->
        Occupations.load_dir(dir)
      end
    end

    @tag :tmp_dir
    test "on invalid JSON", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "occupations.json"), "{not json")
      assert_raise ArgumentError, ~r/occupations.json/, fn -> Occupations.load_dir(dir) end
    end

    @tag :tmp_dir
    test "on an occupation with no id", %{tmp_dir: dir} do
      File.write!(
        Path.join(dir, "occupations.json"),
        ~s({"occupations": [{"creation_aliases": []}]})
      )

      assert_raise ArgumentError, ~r/non-empty string id/, fn -> Occupations.load_dir(dir) end
    end

    @tag :tmp_dir
    test "on an alias that is not a string", %{tmp_dir: dir} do
      File.write!(
        Path.join(dir, "occupations.json"),
        ~s({"occupations": [{"id": "fixer", "address_aliases": [3]}]})
      )

      assert_raise ArgumentError, ~r/non-empty string/, fn -> Occupations.load_dir(dir) end
    end

    @tag :tmp_dir
    test "on a repeated occupation", %{tmp_dir: dir} do
      File.write!(
        Path.join(dir, "occupations.json"),
        ~s({"occupations": [{"id": "fixer"}, {"id": "fixer"}]})
      )

      assert_raise ArgumentError, ~r/repeated/, fn -> Occupations.load_dir(dir) end
    end

    @tag :tmp_dir
    test "on a character aliases value that is not a list", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "occupations.json"), ~s({"occupations": [{"id": "fixer"}]}))
      File.mkdir_p!(Path.join(dir, "npcs"))
      File.write!(Path.join(dir, "npcs/a.json"), ~s({"id": "a", "aliases": "boss"}))
      assert_raise ArgumentError, ~r/aliases: must be a list/, fn -> Occupations.load_dir(dir) end
    end

    test "on an id that is not an adventure id" do
      assert_raise ArgumentError, fn -> Occupations.load("../tin_valley") end
    end
  end
end
