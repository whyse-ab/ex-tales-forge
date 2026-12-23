defmodule TalesForge.Game.Chronicle.Commands.EpithetTest do
  @moduledoc "#1205: role epithets and character aliases route speech from the adventure's data. Pure."
  # async: false - copies a throwaway adventure into the shared priv/adventures
  use ExUnit.Case, async: false

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Commands.Epithet
  alias TalesForge.World.Adventures

  defp character(id, name, traits) do
    [
      %{"fact" => "thing", "id" => id, "name" => name, "kind" => "person"},
      %{"fact" => "at", "thing" => id, "place" => "bar"},
      Map.merge(%{"fact" => "traits", "who" => id}, traits)
    ]
  end

  defp scene(adventure, characters) do
    features =
      if adventure,
        do: [%{"fact" => "features", "features" => [], "adventure_id" => adventure}],
        else: []

    Chronicle.rows(
      features ++
        [%{"fact" => "place", "id" => "bar", "name" => "Bar"}] ++
        character("me", "Me", %{"occupation" => "player"}) ++
        Enum.flat_map(characters, fn {id, name, traits} -> character(id, name, traits) end)
    )
  end

  describe "Tin Valley data" do
    @characters [
      {"brenna", "Brenna Holt", %{"occupation" => "innkeep", "extraversion" => 8}},
      {"hilde", "Hilde Brask", %{"occupation" => "smith", "extraversion" => 5}},
      {"osric", "Osric Vane", %{"occupation" => "guild_steward", "extraversion" => 6}}
    ]

    test "a role epithet routes to the character of that occupation" do
      rows = scene("tin_valley", @characters)
      here = ["brenna", "hilde", "osric"]
      assert Epithet.addressed(rows, here, "Barkeep, an ale.") == "brenna"
      assert Epithet.addressed(rows, here, "Blacksmith, is the forge hot?") == "hilde"
      assert Epithet.addressed(rows, here, "Steward, a word?") == "osric"
    end

    test "a character alias on the traits fact routes to that one character" do
      [brenna, hilde, osric] = @characters
      {id, name, traits} = osric

      rows =
        scene("tin_valley", [
          brenna,
          hilde,
          {id, name, Map.put(traits, "aliases", ["Quillmaster"])}
        ])

      assert Epithet.addressed(rows, ["brenna", "hilde", "osric"], "Quillmaster, a word?") ==
               "osric"
    end

    test "a chronicle with no adventure id reads the default adventure" do
      rows = scene(nil, @characters)

      assert Epithet.addressed(rows, ["brenna", "hilde", "osric"], "Blacksmith, hello.") ==
               "hilde"
    end
  end

  describe "synthetic non-fantasy data" do
    setup do
      dir = Path.join(Adventures.root(), "neon_city")
      File.cp_r!(Path.expand("test/fixtures/occupations/neon_city"), dir)
      on_exit(fn -> File.rm_rf!(dir) end)
      :ok
    end

    @characters [
      {"vex", "Vex", %{"occupation" => "netrunner", "extraversion" => 5}},
      {"mara", "Mara", %{"occupation" => "fixer", "extraversion" => 5}},
      {"kai", "Kai", %{"occupation" => "netrunner", "extraversion" => 2}}
    ]

    test "a role epithet routes by the adventure's address aliases" do
      rows = scene("neon_city", @characters)
      assert Epithet.addressed(rows, ["mara", "kai"], "Broker, got a job?") == "mara"
      assert Epithet.addressed(rows, ["mara", "kai"], "Hacker, got a job?") == "kai"
    end

    test "a character alias from the character definition routes to that character" do
      rows = scene("neon_city", @characters)

      assert Epithet.addressed(rows, ["vex", "mara", "kai"], "Ghost of Sector 7, you there?") ==
               "vex"
    end

    test "a fantasy epithet names nobody in this adventure" do
      rows = scene("neon_city", @characters)
      assert Epithet.addressed(rows, ["vex", "mara", "kai"], "Innkeeper, ale!") == nil
    end
  end
end
