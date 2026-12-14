defmodule TalesForge.Characters.Creation.Read.AliasesTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation.Read.Aliases
  alias TalesForge.World.Adventures.Canon

  doctest Aliases

  setup_all do: %{canon: Canon.load("tin_valley")}

  test "Fredrik's first line: the people, the class and the smith past, with the words that named them",
       %{canon: canon} do
    assert Aliases.read("surly dwarven ex-smith, warhammer warrior, passion for cooking", canon) ==
             [
               {"people", "dwarf", "dwarven"},
               {"class", "warrior", "warrior"},
               {"origin", "smith", "ex-smith"}
             ]
  end

  test "\"ex-miner\" is the miner origin, kept with the player's words", %{canon: canon} do
    assert Aliases.read("I think he should be an ex-miner", canon) == [
             {"origin", "miner", "ex-miner"}
           ]

    assert Aliases.read("a former Miner", canon) == [{"origin", "miner", "former Miner"}]
  end

  test "\"worked as\" is a past cue too, the same list Jev uses", %{canon: canon} do
    assert Aliases.read("he worked as a miner", canon) == [
             {"origin", "miner", "worked as a miner"}
           ]
  end

  test "the same line always gives the same writes", %{canon: canon} do
    line = "A half-elf ranger, once a hunter. His name is Arlo Venn."
    first = Aliases.read(line, canon)
    assert first == Aliases.read(line, canon)

    assert first == [
             {"people", "half_elf", "half-elf"},
             {"class", "ranger", "ranger"},
             {"origin", "hunter", "once a hunter"},
             {"name", "Arlo Venn", "Arlo Venn"}
           ]
  end

  test "a word that is both a class and an origin is the origin only after a past cue",
       %{canon: canon} do
    assert Aliases.read("a sly thief", canon) == [{"class", "thief", "thief"}]
    assert Aliases.read("an ex-thief", canon) == [{"origin", "thief", "ex-thief"}]
  end

  test "a negated word names nothing; a word inside another word names nothing",
       %{canon: canon} do
    assert Aliases.read("not a miner, never a soldier", canon) == []
    assert Aliases.read("guarded and inhuman", canon) == []
  end

  test "a line that names the people writes them as the player's words", %{canon: canon} do
    assert Aliases.read("I'm an elf", canon) == [{"people", "elf", "elf"}]
  end
end
