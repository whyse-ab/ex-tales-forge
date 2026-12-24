defmodule TalesForge.Characters.PosturesTest do
  @moduledoc "#1224 / #1231: load-time validation for a character definition's postures list."
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Postures

  @aldo "priv/adventures/tin_valley/npcs/aldo_of_brennick.json"

  test "Aldo's postures pass load-time validation" do
    aldo = Path.join(File.cwd!(), @aldo) |> File.read!() |> Jason.decode!()
    assert :ok == Postures.validate!(aldo, @aldo)
  end

  test "an invalid posture maslow fails loudly" do
    definition = %{"postures" => [posture("bad", %{}) |> Map.put("maslow", "hungry")]}

    assert_raise ArgumentError, ~r/posture bad: maslow must be one of/, fn ->
      Postures.validate!(definition, "npc.json")
    end
  end

  test "an invalid posture strategy fails loudly" do
    definition = %{"postures" => [posture("bad", %{}) |> Map.put("strategy", "shout")]}

    assert_raise ArgumentError, ~r/posture bad: strategy must be one of/, fn ->
      Postures.validate!(definition, "npc.json")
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
