defmodule TalesForge.Game.Intent.ClarifyTest do
  use ExUnit.Case, async: true

  alias TalesForge.Game.Actions.IntentExtraction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Intent.Clarify

  doctest Clarify

  @packs "priv/adventures/tin_valley"

  # An NPC's details as the intent context carries them (Cast.details/1),
  # from the pack's own OCEAN, Maslow level and mood.
  defp from_pack(path) do
    file = path |> File.read!() |> Jason.decode!()

    %{
      "ocean" => get_in(file, ["motivations", "personality_traits"]),
      "maslow" => file["maslow"],
      "disposition" => get_in(file, ["motivations", "mood"])
    }
  end

  defp brenna, do: from_pack("#{@packs}/npcs/innkeep.json")
  defp hilde, do: from_pack("#{@packs}/extensions/inn_world/npcs/smith.json")

  describe "style from the asker's own data" do
    test "Brenna (pack: A 8, C 7, belonging, cheerful) is patient: helpful" do
      assert Clarify.patience(brenna()) == 8.6
      assert Clarify.style(brenna()) == :helpful
    end

    test "Hilde (pack: A 4, C 8, safety, uneasy) is impatient: a brush-off" do
      assert Clarify.patience(hilde()) == 2.6
      assert Clarify.style(hilde()) == :brusque
    end

    test "unmet low needs lower patience" do
      hungry = %{brenna() | "maslow" => "physiological"}
      assert Clarify.patience(hungry) == Clarify.patience(brenna()) - 4.0
      assert Clarify.style(hungry) == :brusque
    end

    test "brusque clarify prompt section uses terse in-character wording, not Speak plainly" do
      section =
        TalesForge.Game.Context.player_request_section(%{
          clarify: %{"style" => "brusque", "words" => "Yes.", "npc" => "Hilde Brask"}
        })

      assert section =~ "Hilde Brask is short on time"
      assert section =~ "What is it you want?"
      refute section =~ ~r/speak plainly/i
    end

    test "mood shifts it a little, and a missing mood is neutral" do
      assert Clarify.patience(Map.delete(brenna(), "disposition")) == 7.6
      assert Clarify.patience(%{hilde() | "disposition" => "cheerful"}) == 4.6
    end
  end

  describe "decide/1" do
    defp buy_reading(params, target \\ "innkeep") do
      %{
        action: :buy,
        target: target,
        confidence: 0.95,
        top2: [:buy],
        action_probabilities: %{buy: 0.95},
        extraction: %IntentExtraction{
          overall_intent: "x",
          actions: [%SingleAction{action_type: :buy, target: target, parameters: params}]
        }
      }
    end

    @context %{
      "present_npcs" => ["innkeep"],
      "npc_details" => %{"innkeep" => %{"name" => "Brenna Holt"}},
      "npc_stock" => %{
        "innkeep" => [
          %{"id" => "stew_bowl", "name" => "Bowl of Stew", "price_copper" => 5, "quantity" => 3},
          %{"id" => "ale_mug", "name" => "Mug of Ale", "price_copper" => 2, "quantity" => 9}
        ]
      }
    }

    test "a buy whose words name an item, or with an item, acts" do
      assert :act =
               Clarify.decide(%Clarify.Input{
                 reading: buy_reading(%{}),
                 context: @context,
                 words: "An ale, please."
               })

      assert :act =
               Clarify.decide(%Clarify.Input{
                 reading: buy_reading(%{"item_id" => "ale_mug"}),
                 context: @context
               })
    end

    # Gavin, prod session c99e15c0, turn 2: the whole order is in quotes.
    # Jev read buy at 0.99; the quoted words name the ale and the stew.
    test "an order said in quotes names its goods and acts (#831)" do
      reading = %{buy_reading(%{}) | confidence: 0.99, action_probabilities: %{buy: 0.99}}

      context =
        put_in(@context, ["npc_stock", "innkeep"], [
          %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2, "quantity" => 72},
          %{"id" => "stew_bowl", "name" => "Bowl of Stew", "price_copper" => 5, "quantity" => 20}
        ])

      words =
        ~s("First time here, thank you. I think I will have both the ale and the stew please")

      assert Clarify.decide(%Clarify.Input{reading: reading, context: context, words: words}) ==
               :act
    end

    # Live Jev's read of Gentry's v353 Tin Valley T14 (`TalesForge.JevLive`):
    # buy 0.64 or speak 0.36, no target, in the clarify band.
    test "the band's clarify lists the readings" do
      turn = {"tin_valley", 14}
      reading = Map.merge(buy_reading(%{}, nil), TalesForge.JevLive.reading(turn))
      words = TalesForge.JevLive.text(turn)

      assert {:clarify, %Clarify{candidates: ["buy", "talk to them"]}} =
               Clarify.decide(%Clarify.Input{reading: reading, band: :clarify, words: words})
    end

    test "a buy that names nothing for sale acts: the chronicle answers it (#920)" do
      assert :act =
               Clarify.decide(%Clarify.Input{
                 reading: buy_reading(%{}),
                 context: @context,
                 words: "I order a meal."
               })
    end

    test "a bare 'yes' with no open offer stays talk" do
      reading = %{
        action: :speak,
        target: "innkeep",
        confidence: 0.95,
        top2: [:speak],
        action_probabilities: %{speak: 0.95}
      }

      assert :act =
               Clarify.decide(%Clarify.Input{reading: reading, context: @context, words: "Yes."})
    end
  end
end
