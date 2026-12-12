defmodule TalesForge.Game.WorldCanonTest do
  # Writes throwaway packs into priv/adventures, so not async.
  use ExUnit.Case, async: false

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Game.{Adventures, WorldCanon}

  # A throwaway adventure whose canon.json is `canon` (a map, or a string as written).
  defp install(canon) do
    id = "zz_test_canon_#{System.unique_integer([:positive])}"
    dir = Path.join([:code.priv_dir(:ex_tales_forge), "adventures", id])
    File.mkdir_p!(dir)

    File.write!(
      Path.join(dir, "canon.json"),
      if(is_binary(canon), do: canon, else: Jason.encode!(canon))
    )

    on_exit(fn -> File.rm_rf!(dir) end)
    id
  end

  defp entry(id), do: %{"id" => id, "label" => String.capitalize(id), "blurb" => "A blurb."}

  defp valid do
    %{
      "peoples" => [entry("human"), entry("elf")],
      "classes" => [entry("none"), entry("ranger")],
      "origins" => [entry("miner")]
    }
  end

  describe "every shipped pack" do
    # A bad id in a canon.json fails here, in CI, and never at request time.
    for %Adventures{id: id} <- Adventures.list() do
      test "#{id} loads, and offers what the creation screen offers today" do
        id = unquote(id)
        canon = WorldCanon.load(id)
        options = CC.options(id)

        assert canon.adventure_id == id
        assert Enum.map(canon.peoples, & &1.id) == Enum.map(options.races, & &1.id)
        assert Enum.map(canon.classes, & &1.id) == Enum.map(options.classes, & &1.id)
        assert Enum.map(canon.origins, & &1.id) == Enum.map(options.occupations, & &1.id)
      end
    end

    test "blurbs are prose for the player: no game numbers" do
      for %Adventures{id: id} <- Adventures.list(),
          kind <- [:peoples, :classes, :origins],
          entry <- Map.fetch!(WorldCanon.load(id), kind) do
        refute entry.blurb =~ ~r/[+-]\d/, "#{id} #{entry.id}: #{entry.blurb}"
      end
    end
  end

  test "load/1 returns entries for a valid canon" do
    canon = valid() |> install() |> WorldCanon.load()

    assert [
             %WorldCanon.Entry{id: "human", label: "Human", blurb: "A blurb."},
             %WorldCanon.Entry{id: "elf"}
           ] = canon.peoples

    assert Enum.map(canon.origins, & &1.id) == ["miner"]
  end

  test "an unknown id is refused, per kind" do
    for {kind, bad} <- [{"peoples", "orc"}, {"classes", "bard"}, {"origins", "astronaut"}] do
      id = valid() |> Map.put(kind, [entry(bad)]) |> install()

      assert_raise ArgumentError, ~r/unknown #{kind} \["#{bad}"\]/, fn -> WorldCanon.load(id) end
    end
  end

  test "an origin is a creation choice, not any occupation label" do
    # `ruler` is an occupation label but not one a player can start as.
    id = valid() |> Map.put("origins", [entry("ruler")]) |> install()

    assert_raise ArgumentError, ~r/unknown origins \["ruler"\]/, fn -> WorldCanon.load(id) end
  end

  test "a repeated id, an empty list, a missing kind and an unknown key are refused" do
    repeated = valid() |> Map.put("peoples", [entry("human"), entry("human")]) |> install()

    assert_raise ArgumentError, ~r/repeated peoples \["human"\]/, fn ->
      WorldCanon.load(repeated)
    end

    empty = valid() |> Map.put("classes", []) |> install()

    assert_raise ArgumentError, ~r/classes must be a non-empty list/, fn ->
      WorldCanon.load(empty)
    end

    missing = valid() |> Map.delete("origins") |> install()

    assert_raise ArgumentError, ~r/origins must be a non-empty list/, fn ->
      WorldCanon.load(missing)
    end

    extra = valid() |> Map.put("moons", []) |> install()
    assert_raise ArgumentError, ~r/unknown keys \["moons"\]/, fn -> WorldCanon.load(extra) end
  end

  test "an entry needs an id, a label and a blurb" do
    id = valid() |> Map.put("peoples", [%{"id" => "human", "label" => "Human"}]) |> install()

    assert_raise ArgumentError, ~r/an entry needs id, label and blurb/, fn ->
      WorldCanon.load(id)
    end
  end

  test "a missing canon.json, and an id that is not a pack id, raise" do
    assert_raise ArgumentError, ~r/canon\.json missing/, fn ->
      WorldCanon.load("generic_demo")
    end

    assert_raise ArgumentError, ~r/not an adventure id/, fn ->
      WorldCanon.load("../tin_valley")
    end
  end
end
