defmodule TalesForge.Characters.MindTest do
  @moduledoc """
  #1231 (decision 0116): pure mind step, bounded signed trust, idempotent
  turn application, rescaled Aldo postures, and closed mood/strategy sets.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Mind

  @aldo "priv/adventures/tin_valley/npcs/aldo_of_brennick.json"
  @pins ["wagon_pin", "water_gate_pin"]

  setup_all do
    path = Path.join(File.cwd!(), @aldo)
    %{aldo: path |> File.read!() |> Jason.decode!()}
  end

  defp state(definition, opts) do
    %{
      definition: definition,
      trust: Keyword.get(opts, :trust, 0.0),
      mood: Keyword.get(opts, :mood, "calm"),
      runtime: Keyword.get(opts, :runtime, %{}),
      turn_number: Keyword.get(opts, :turn_number, 1)
    }
  end

  defp facts(opts) do
    %{
      items: Keyword.get(opts, :items, []),
      shown_items: Keyword.get(opts, :shown, []),
      witnesses: Keyword.get(opts, :witnesses, []),
      trust: Keyword.get(opts, :trust, 0.0)
    }
  end

  describe "posture picking with rescaled Aldo thresholds (-1.0..1.0)" do
    test "falls back to the default esteem posture when no posture matches", %{aldo: aldo} do
      posture = Mind.pick_posture(aldo, facts(trust: 0.9))

      assert posture.id == "default"
      assert posture.maslow == "esteem"
      assert posture.concerns == aldo["concerns"]
      assert posture.stance == nil
    end

    test "a character without postures always gets its default maslow and concerns" do
      definition = %{"maslow" => "safety", "concerns" => [%{"text" => "Stay warm"}]}
      posture = Mind.pick_posture(definition, facts(items: @pins, witnesses: ["marit_harrow"]))

      assert %{id: "default", maslow: "safety", concerns: [%{"text" => "Stay warm"}]} = posture
    end

    test "private confrontation with tunnel pins and trust 0 holds a tight cover", %{aldo: aldo} do
      posture = Mind.pick_posture(aldo, facts(items: @pins, trust: 0.0))

      assert posture.id == "confronted_privately_guarded"
      assert posture.maslow == "safety"
      assert posture.strategy == "deny"
      assert posture.stance =~ "invents no witnesses"
    end

    test "private confrontation with tunnel pins and trust 0.4 bargains quietly", %{aldo: aldo} do
      posture = Mind.pick_posture(aldo, facts(items: @pins, trust: 0.4))

      assert posture.id == "confronted_privately_trusted"
      assert posture.maslow == "safety"
      assert posture.strategy == "bargain"
      assert posture.stance =~ "bargains quietly"
    end

    test "a shown tally slip alone is tunnel evidence too", %{aldo: aldo} do
      assert Mind.pick_posture(aldo, facts(shown: ["guild_tally_slip"], trust: 0.3)).id ==
               "confronted_privately_trusted"
    end

    test "public confrontation with Marit present and trust 0 deflects and looks for a way out",
         %{
           aldo: aldo
         } do
      posture =
        Mind.pick_posture(aldo, facts(items: @pins, witnesses: ["marit_harrow"], trust: 0.0))

      assert posture.id == "exposed_publicly_cornered"
      assert posture.maslow == "safety"
      assert posture.strategy == "deflect"
      assert posture.stance =~ "way out"
    end

    test "public confrontation with Elin present and trust 0.6 confesses to keep the widows safe",
         %{
           aldo: aldo
         } do
      posture =
        Mind.pick_posture(aldo, facts(items: @pins, witnesses: ["elin_harrow"], trust: 0.6))

      assert posture.id == "exposed_publicly_trusted"
      assert posture.maslow == "belonging"
      assert posture.strategy == "confess"
      assert posture.stance =~ "confesses"
    end

    test "witnesses without tunnel evidence keep the default posture", %{aldo: aldo} do
      assert Mind.pick_posture(aldo, facts(witnesses: ["marit_harrow"], trust: 0.0)).id ==
               "default"
    end
  end

  describe "bounded signed trust" do
    test "polite/helpful move raises trust slowly; hostile/pressure move lowers it sharply", %{
      aldo: aldo
    } do
      {polite, polite_strategy} =
        Mind.step(state(aldo, trust: 0.0), %{kind: :polite, command: :say})

      {pressure, pressure_strategy} =
        Mind.step(state(aldo, trust: 0.0), %{kind: :pressure, items: @pins})

      {hostile, hostile_strategy} = Mind.step(state(aldo, trust: 0.0), %{kind: :hostile})

      assert polite.trust > 0.0
      assert pressure.trust < 0.0
      assert hostile.trust < pressure.trust
      assert abs(pressure.trust_delta) > polite.trust_delta
      assert abs(hostile.trust_delta) > polite.trust_delta

      assert polite_strategy in Mind.strategies()
      assert pressure_strategy in Mind.strategies()
      assert hostile_strategy in Mind.strategies()
      assert polite.mood in Mind.moods()
      assert pressure.mood in Mind.moods()
      assert hostile.mood in Mind.moods()
    end

    test "trust never leaves -1.0..1.0", %{aldo: aldo} do
      {high, _} = Mind.step(state(aldo, trust: 0.99), %{kind: :helpful})
      {low, _} = Mind.step(state(aldo, trust: -0.95), %{kind: :hostile})

      assert high.trust == 1.0
      assert low.trust == -1.0
    end
  end

  describe "idempotent turn application" do
    test "pure step/2 changes nothing when runtime already holds the turn number", %{aldo: aldo} do
      {first, strategy} =
        Mind.step(state(aldo, trust: 0.0, turn_number: 5), %{
          items: @pins,
          witnesses: ["marit_harrow"],
          command: :say,
          turn_number: 5
        })

      assert first.changed? == true
      assert strategy == "deflect"

      runtime = %{
        "mind_turn" => 5,
        "posture" => first.posture_id,
        "strategy" => first.strategy
      }

      {second, second_strategy} =
        Mind.step(
          state(aldo, trust: first.trust, mood: first.mood, runtime: runtime, turn_number: 5),
          %{
            items: @pins,
            witnesses: ["marit_harrow"],
            command: :say,
            turn_number: 5
          }
        )

      assert second.changed? == false
      assert second.trust == first.trust
      assert second.trust_delta == 0.0
      assert second.mood == first.mood
      assert second.posture_id == first.posture_id
      assert second_strategy == strategy
    end
  end
end
