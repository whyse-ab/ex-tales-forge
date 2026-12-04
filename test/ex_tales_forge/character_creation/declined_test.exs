defmodule TalesForge.CharacterCreation.DeclinedTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation
  alias TalesForge.CharacterCreation.{Declined, Parts}
  alias TalesForge.Game.WorldCanon

  setup_all do
    %{peoples: WorldCanon.load("tin_valley").peoples}
  end

  defp gm(writes),
    do: %{CharacterCreation.new("tin_valley") | parts: Parts.put_all(%{}, writes, {:gm, 1})}

  test "a player write over a GM value declines it; the GM then cannot write it" do
    d =
      Declined.put_all(
        gm([{"people", "elf", nil}]),
        [{"people", "dwarf", "dwarven"}],
        {:player, 2}
      )

    assert d.declined == %{"people" => ["elf"]}

    d = Declined.put_all(d, [{"people", :clear, nil}], {:player, 3})
    d = Declined.put_all(d, [{"people", "elf", nil}], {:gm, 3})
    assert Parts.value(d.parts, "people") == nil
    d = Declined.put_all(d, [{"people", "gnome", nil}], {:gm, 4})
    assert Parts.value(d.parts, "people") == "gnome"
  end

  test "only the last five values of a part are kept" do
    d =
      Enum.reduce(1..7, CharacterCreation.new("tin_valley"), fn i, d ->
        d
        |> Declined.put_all([{"name", "Gm#{i}", nil}], {:gm, i})
        |> Declined.put_all([{"name", "Me#{i}", nil}], {:player, i})
        |> Declined.put_all([{"name", :clear, nil}], {:player, i})
      end)

    assert d.declined["name"] == ~w(Gm7 Gm6 Gm5 Gm4 Gm3)
  end

  test "chips: none for a part the player or a tweak set; else every entry but the shown and declined",
       %{peoples: peoples} do
    ids = fn parts, declined ->
      Enum.map(Declined.options(%{parts: parts, declined: declined}, "people", peoples), & &1.id)
    end

    assert ids.(%{}, %{}) == Enum.map(peoples, & &1.id)
    assert ids.(Parts.put_all(%{}, [{"people", "elf", nil}], {:player, 1}), %{}) == []
    assert ids.(Parts.put_all(%{}, [{"people", "elf", nil}], {:tweak, 1}), %{}) == []

    gm = Parts.put_all(%{}, [{"people", "elf", nil}], {:gm, 1})
    assert ids.(gm, %{"people" => ["dwarf"]}) == ~w(human gnome half_elf halfling)
  end
end
