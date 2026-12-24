defmodule TalesForge.Characters.PosturesTest do
  @moduledoc "#1224: the pure posture evaluator picks Aldo's posture from live Chronicle facts."
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Postures

  @aldo "priv/adventures/tin_valley/npcs/aldo_of_brennick.json"
  @pins ["wagon_pin", "water_gate_pin"]

  setup_all do
    path = Path.join(File.cwd!(), @aldo)
    %{aldo: path |> File.read!() |> Jason.decode!()}
  end

  defp facts(opts) do
    %{
      items: Keyword.get(opts, :items, []),
      shown_items: Keyword.get(opts, :shown, []),
      witnesses: Keyword.get(opts, :witnesses, []),
      trust: Keyword.get(opts, :trust, 0)
    }
  end

  test "falls back to the default esteem posture when no posture matches", %{aldo: aldo} do
    posture = Postures.pick(aldo, facts(trust: 3))

    assert posture.id == "default"
    assert posture.maslow == "esteem"
    assert posture.concerns == aldo["concerns"]
    assert posture.stance == nil
  end

  test "a character without postures always gets its default maslow and concerns" do
    definition = %{"maslow" => "safety", "concerns" => [%{"text" => "Stay warm"}]}
    posture = Postures.pick(definition, facts(items: @pins, witnesses: ["marit_harrow"]))

    assert %{id: "default", maslow: "safety", concerns: [%{"text" => "Stay warm"}]} = posture
  end

  test "private confrontation with tunnel pins and trust 0 holds a tight cover", %{aldo: aldo} do
    posture = Postures.pick(aldo, facts(items: @pins, trust: 0))

    assert posture.id == "confronted_privately_guarded"
    assert posture.maslow == "safety"
    assert posture.stance =~ "invents no witnesses"
  end

  test "private confrontation with tunnel pins and trust 2 bargains quietly", %{aldo: aldo} do
    posture = Postures.pick(aldo, facts(items: @pins, trust: 2))

    assert posture.id == "confronted_privately_trusted"
    assert posture.maslow == "safety"
    assert posture.stance =~ "bargains quietly"
  end

  test "a shown tally slip alone is tunnel evidence too", %{aldo: aldo} do
    assert Postures.pick(aldo, facts(shown: ["guild_tally_slip"], trust: 1)).id ==
             "confronted_privately_trusted"
  end

  test "public confrontation with Marit present and trust 0 deflects and looks for a way out", %{
    aldo: aldo
  } do
    posture = Postures.pick(aldo, facts(items: @pins, witnesses: ["marit_harrow"], trust: 0))

    assert posture.id == "exposed_publicly_cornered"
    assert posture.maslow == "safety"
    assert posture.stance =~ "way out"
  end

  test "public confrontation with Elin present and trust 2 confesses to keep the widows safe", %{
    aldo: aldo
  } do
    posture = Postures.pick(aldo, facts(items: @pins, witnesses: ["elin_harrow"], trust: 2))

    assert posture.id == "exposed_publicly_trusted"
    assert posture.maslow == "belonging"
    assert posture.stance =~ "confesses"
  end

  test "witnesses without tunnel evidence keep the default posture", %{aldo: aldo} do
    assert Postures.pick(aldo, facts(witnesses: ["marit_harrow"], trust: 0)).id == "default"
  end

  test "the first matching posture wins" do
    definition = %{
      "maslow" => "esteem",
      "concerns" => [],
      "postures" => [
        posture("first", %{"min_trust" => 1}),
        posture("second", %{})
      ]
    }

    assert Postures.pick(definition, facts(trust: 2)).id == "first"
    assert Postures.pick(definition, facts(trust: 0)).id == "second"
  end

  test "an invalid posture maslow fails loudly" do
    definition = %{"postures" => [posture("bad", %{}) |> Map.put("maslow", "hungry")]}

    assert_raise ArgumentError, ~r/posture bad: maslow must be one of/, fn ->
      Postures.pick(definition, facts([]))
    end
  end

  test "malformed postures fail loudly" do
    for {bad, message} <- [
          {"exposed", ~r/postures must be a list/},
          {["exposed"], ~r/each posture must be a map/},
          {[posture("p", %{}) |> Map.delete("id")], ~r/non-empty id/},
          {[posture("p", %{"has_item" => ["wagon_pin"]})], ~r/unknown when condition/},
          {[posture("p", %{"has_any_item" => "wagon_pin"})], ~r/non-empty list of ids/},
          {[posture("p", %{"min_trust" => "two"})], ~r/min_trust must be a number/},
          {[posture("p", [])], ~r/when must be a map/},
          {[posture("p", %{}) |> Map.put("concerns", [])], ~r/concerns must be a list of 1/},
          {[posture("p", %{}) |> Map.put("stance", "")], ~r/stance must be/}
        ] do
      assert_raise ArgumentError, message, fn ->
        Postures.validate!(%{"postures" => bad}, "npc.json")
      end
    end
  end

  defp posture(id, conditions) do
    %{
      "id" => id,
      "when" => conditions,
      "maslow" => "safety",
      "concerns" => [%{"text" => "Stay safe"}],
      "stance" => "The character stays safe."
    }
  end
end
