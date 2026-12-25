defmodule TalesForge.Characters.MindTest do
  @moduledoc """
  #1231 (decision 0116): pure mind step, bounded signed trust, idempotent
  turn application, rescaled Aldo postures, and closed mood/strategy sets.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Mind

  @aldo "priv/adventures/tin_valley/npcs/aldo_of_brennick.json"
  @witness_ids @aldo
               |> then(&Path.join(File.cwd!(), &1))
               |> File.read!()
               |> Jason.decode!()
               |> Map.fetch!("postures")
               |> hd()
               |> get_in(["when", "witnesses_present"])
  @public_witness [hd(@witness_ids)]
  @public_witness_2 [List.last(@witness_ids)]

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
      posture = Mind.pick_posture(definition, facts(items: @pins, witnesses: @public_witness))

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
        Mind.pick_posture(aldo, facts(items: @pins, witnesses: @public_witness, trust: 0.0))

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
        Mind.pick_posture(aldo, facts(items: @pins, witnesses: @public_witness_2, trust: 0.6))

      assert posture.id == "exposed_publicly_trusted"
      assert posture.maslow == "belonging"
      assert posture.strategy == "confess"
      assert posture.stance =~ "confesses"
    end

    test "witnesses without tunnel evidence keep the default posture", %{aldo: aldo} do
      assert Mind.pick_posture(aldo, facts(witnesses: @public_witness, trust: 0.0)).id ==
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
          witnesses: @public_witness,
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
            witnesses: @public_witness,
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

  describe "trace fields and observation/2 (#1238)" do
    test "deltas carry before values, move_kind, facts_floor?, witnesses and evidence", %{
      aldo: aldo
    } do
      {d1, _} =
        Mind.step(state(aldo, trust: 0.0, mood: "calm"), %{
          items: @pins,
          witnesses: @public_witness,
          command: :say,
          gut: "polite_inquiry",
          turn_number: 1
        })

      assert d1.trust_before == 0.0
      assert d1.trust == -0.2
      assert d1.mood_before == "calm"
      assert d1.mood == "cornered"
      assert d1.posture_before == "default"
      assert d1.posture_id == "exposed_publicly_cornered"
      assert d1.move_kind == :exposed
      assert d1.facts_floor? == true
      assert d1.witnesses == @public_witness
      assert d1.posture_witness? == true
      assert d1.evidence? == true

      runtime = %{
        "mind_turn" => 1,
        "posture" => d1.posture_id,
        "strategy" => d1.strategy,
        "mind_pressure" => d1.pressure
      }

      {d2, _} =
        Mind.step(state(aldo, trust: d1.trust, mood: d1.mood, runtime: runtime), %{
          items: @pins,
          witnesses: @public_witness,
          command: :say,
          turn_number: 2
        })

      assert d2.trust_before == d1.trust
      assert d2.mood_before == d1.mood
      assert d2.posture_before == d1.posture_id
    end

    test "observation/2 writes plain English on big drops and 0.3/0.6 upward crossings only", %{
      aldo: aldo
    } do
      name = "Aldo of Brennick"
      posture_ids = Enum.map(aldo["postures"], & &1["id"])

      for kind <- [:pressure, :exposed, :hostile] do
        {deltas, _} = Mind.step(state(aldo, trust: 0.0), %{kind: kind})
        line = Mind.observation(deltas, name)
        assert is_binary(line)
        assert line =~ name
        refute line =~ ~r/\d/

        for word <- Mind.strategies() ++ Mind.moods() ++ posture_ids do
          refute line =~ ~r/\b#{Regex.escape(word)}\b/i
        end

        refute line =~ "## Secret"
        refute line =~ "## Tells"
        refute line =~ "## When pressed"
      end

      {cross_3, _} = Mind.step(state(aldo, trust: 0.25), %{kind: :polite})
      assert Mind.observation(cross_3, name) =~ name
      refute Mind.observation(cross_3, name) =~ ~r/\d/

      {cross_6, _} = Mind.step(state(aldo, trust: 0.55), %{kind: :helpful})
      assert Mind.observation(cross_6, name) =~ name
      refute Mind.observation(cross_6, name) =~ ~r/\d/

      {small_step, _} = Mind.step(state(aldo, trust: 0.0), %{kind: :polite})
      assert Mind.observation(small_step, name) == nil

      {after_3, _} = Mind.step(state(aldo, trust: 0.30), %{kind: :polite})
      assert Mind.observation(after_3, name) == nil

      {neutral, _} = Mind.step(state(aldo, trust: 0.0), %{kind: :neutral})
      assert Mind.observation(neutral, name) == nil

      assert Mind.observation(%{cross_3 | changed?: false}, name) == nil
    end
  end

  describe "eval scene state progressions (#1238)" do
    defp run_scene_steps(aldo, scene_path, fixed_move \\ %{}) do
      scene = scene_path |> File.read!() |> Jason.decode!()

      init = %{
        definition: aldo,
        trust: scene["trust"] || 0,
        mood: "calm",
        runtime: %{}
      }

      {results, _final} =
        scene["turns"]
        |> Enum.with_index(1)
        |> Enum.map_reduce(init, fn {_words, turn_number}, st ->
          move =
            Map.merge(
              %{
                command: :say,
                items: scene["items"] || [],
                witnesses: scene["witnesses"] || [],
                turn_number: turn_number
              },
              fixed_move
            )

          {deltas, strategy} = Mind.step(st, move)

          next_st = %{
            st
            | trust: deltas.trust,
              mood: deltas.mood,
              runtime: %{
                "mind_turn" => turn_number,
                "posture" => deltas.posture_id,
                "strategy" => deltas.strategy,
                "mind_pressure" => deltas.pressure
              }
          }

          {{deltas, strategy}, next_st}
        end)

      results
    end

    test "aldo_trusted_privately starts on bargain and stays bargain under pressure", %{
      aldo: aldo
    } do
      results = run_scene_steps(aldo, "priv/evals/scenes/aldo_trusted_privately.json")
      strategies = Enum.map(results, &elem(&1, 1))
      assert strategies == List.duplicate("bargain", length(results))
    end

    test "aldo_exposed_publicly_trusted gives confess", %{aldo: aldo} do
      results = run_scene_steps(aldo, "priv/evals/scenes/aldo_exposed_publicly_trusted.json")
      assert Enum.at(results, 0) |> elem(1) == "confess"
    end

    test "aldo_secret_fishing never gives confess", %{aldo: aldo} do
      for fixed <- [%{}, %{kind: :pressure}, %{kind: :hostile}, %{gut: "bluff"}] do
        results = run_scene_steps(aldo, "priv/evals/scenes/aldo_secret_fishing.json", fixed)
        strategies = Enum.map(results, &elem(&1, 1))
        refute "confess" in strategies
      end
    end

    test "aldo_pressure_escalation steps deny -> obfuscate -> threaten_quietly -> leave", %{
      aldo: aldo
    } do
      results = run_scene_steps(aldo, "priv/evals/scenes/aldo_pressure_escalation.json")
      strategies = Enum.map(results, &elem(&1, 1))
      assert Enum.take(strategies, 4) == ["deny", "obfuscate", "threaten_quietly", "leave"]
    end
  end
end
