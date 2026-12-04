defmodule TalesForgeWeb.CreationLive.QueueTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.{Conversation, Draft}
  alias TalesForge.CharacterCreation.Parts.Part
  alias TalesForgeWeb.CreationLive.Queue

  defp draft(turns, parts \\ %{}) do
    players = Enum.count(turns, &match?({:player, _}, &1))
    talk = %Conversation{adventure_id: "tin_valley", turns: turns, player_turns: players}
    %Draft{adventure_id: "tin_valley", seed_key: "k", conversation: talk, parts: parts}
  end

  defp part(value, by, turn), do: %Part{value: value, set_by: by, words: nil, turn: turn}

  describe "merge/3" do
    test "the lines said while the GM thought go after its answer, with their parts" do
      asked = [gm: "Who?", player: "A miner."]
      answered = draft(asked ++ [gm: "Which road?"], %{"name" => part("Senn", :gm, 1)})

      current =
        draft(asked ++ [player: "Call me Kit."], %{
          "name" => part("Kit", :player, 2),
          "origin" => part("miner", :player, 1)
        })

      assert {merged, 1} = Queue.merge(answered, current, length(asked))

      assert merged.conversation.turns ==
               [gm: "Who?", player: "A miner.", gm: "Which road?", player: "Call me Kit."]

      assert merged.conversation.player_turns == 2
      assert merged.parts["name"].value == "Kit"
      assert merged.parts["origin"].value == "miner"
    end

    test "nothing said meanwhile: the answer as it is" do
      answered = draft(gm: "Who?", player: "A miner.", gm: "Which road?")
      current = draft(gm: "Who?", player: "A miner.")
      assert Queue.merge(answered, current, 2) == {answered, 0}
    end

    test "clearing a GM part while it thinks keeps the clear and the declined value" do
      asked = [gm: "Who?", player: "A miner."]
      asked_parts = %{"look" => part("A green cloak.", :gm, 1)}

      answered =
        draft(asked ++ [gm: "A red hood, then."], %{
          "look" => part("A red hood.", :gm, 2),
          "carry" => part("Wary.", :gm, 2)
        })

      current =
        draft(asked, %{})
        |> Map.put(:declined, %{"look" => ["A green cloak."]})

      assert {merged, 0} =
               Queue.merge(answered, current, %{from: length(asked), asked_parts: asked_parts})

      refute Map.has_key?(merged.parts, "look")
      assert merged.parts["carry"].value == "Wary."
      assert merged.declined == %{"look" => ["A green cloak."]}
    end

    test "replacing a GM part while it thinks keeps the player's value and the declined entry" do
      asked = [gm: "Who?", player: "A miner."]

      answered =
        draft(asked ++ [gm: "A red hood, then."], %{
          "look" => part("A red hood.", :gm, 2),
          "carry" => part("Wary.", :gm, 2)
        })

      current =
        draft(asked, %{"look" => part("Tall, with a scar.", :player, 1)})
        |> Map.put(:declined, %{"look" => ["A green cloak."]})

      assert {merged, 0} = Queue.merge(answered, current, length(asked))
      assert merged.parts["look"] == part("Tall, with a scar.", :player, 1)
      assert merged.parts["carry"].value == "Wary."
      assert merged.declined == %{"look" => ["A green cloak."]}
    end
  end

  test "asked/2 is the talk the GM was asked about, for the apology after a crash" do
    talk = draft(gm: "Who?", player: "A miner.", player: "Kit.").conversation
    assert %{turns: [gm: "Who?", player: "A miner."], player_turns: 1} = Queue.asked(talk, 2)
  end

  test "lost_answer?/1: the last line is the player's and was not asked again yet" do
    lost = draft(gm: "Who?", player: "A miner.")
    assert Queue.lost_answer?(lost)
    refute Queue.lost_answer?(%{lost | reasked: 1})
    refute Queue.lost_answer?(draft(gm: "Who?", player: "A miner.", gm: "Which road?"))
    refute Queue.lost_answer?(%Draft{adventure_id: "tin_valley", seed_key: "k"})
  end
end
