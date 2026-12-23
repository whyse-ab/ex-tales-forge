defmodule TalesForge.Characters.Creation.Read.AliasesAdventureTest do
  @moduledoc "#1205: creation aliases of an origin come from the adventure's occupations.json."
  # async: false - copies a throwaway adventure into the shared priv/adventures, and removes its occupations.json
  use ExUnit.Case, async: false

  alias TalesForge.Characters.Creation.Read.Aliases
  alias TalesForge.World.Adventures
  alias TalesForge.World.Adventures.Canon

  setup do
    dir = Path.join(Adventures.root(), "neon_city")
    File.cp_r!(Path.expand("test/fixtures/occupations/neon_city"), dir)
    on_exit(fn -> File.rm_rf!(dir) end)

    neon = %Canon{
      adventure_id: "neon_city",
      origins: [
        %Canon.Entry{id: "netrunner", label: "Netrunner", blurb: "Runs the net."},
        %Canon.Entry{id: "fixer", label: "Fixer", blurb: "Brokers deals."}
      ]
    }

    %{neon: neon}
  end

  test "an origin is named by a creation alias of the adventure", %{neon: neon} do
    assert Aliases.read("she is a hacker", neon) == [{"origin", "netrunner", "hacker"}]
    assert Aliases.read("a retired broker", neon) == [{"origin", "fixer", "retired broker"}]
    assert Aliases.read("an ex-decker", neon) == [{"origin", "netrunner", "ex-decker"}]
  end

  test "an origin is named by its label, and a fantasy word names nothing", %{neon: neon} do
    assert Aliases.read("a netrunner", neon) == [{"origin", "netrunner", "netrunner"}]
    assert Aliases.read("an innkeeper and a smith", neon) == []
  end

  test "a missing occupations.json fails loudly", %{neon: neon} do
    File.rm!(Path.join([Adventures.root(), "neon_city", "occupations.json"]))

    assert_raise ArgumentError, ~r/occupations.json missing/, fn ->
      Aliases.read("a hacker", neon)
    end
  end
end
