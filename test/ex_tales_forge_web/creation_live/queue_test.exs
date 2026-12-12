defmodule TalesForgeWeb.CreationLive.QueueTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation.{Adjustments, Conversation, Draft}
  alias TalesForge.Characters.Creation.Parts.Part
  alias TalesForgeWeb.CreationLive.Queue

  @identity [:adventure_id, :seed_key]
  @gm_owned [:conversation, :parts]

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

    test "a blank save while the GM thinks is kept, so Begin will not refill it" do
      asked = [gm: "Who?", player: "A miner."]
      asked_parts = %{"look" => part("A green cloak.", :gm, 1)}

      answered =
        draft(asked ++ [gm: "A red hood, then."], %{"look" => part("A red hood.", :gm, 2)})

      current =
        draft(asked, %{})
        |> Map.put(:declined, %{"look" => ["A green cloak."]})
        |> Map.put(:cleared, ["look"])

      assert {merged, 0} =
               Queue.merge(answered, current, %{from: length(asked), asked_parts: asked_parts})

      refute Map.has_key?(merged.parts, "look")
      assert merged.cleared == ["look"]
      assert merged.declined == %{"look" => ["A green cloak."]}
    end

    test "a late GM line after a fill keeps filled_at" do
      asked = [gm: "Who?", player: "A miner."]
      at = ~U[2026-12-05 08:00:00Z]
      answered = draft(asked ++ [gm: "Which road?"], %{"carry" => part("Wary.", :gm, 2)})
      current = draft(asked, %{}) |> Map.put(:filled_at, at)

      assert {merged, 0} = Queue.merge(answered, current, length(asked))
      assert merged.filled_at == at
      assert merged.parts["carry"].value == "Wary."
    end

    test "only the GM-owned fields come from the answer; every other Draft field stays the player's" do
      asked = [gm: "Who?", player: "A miner."]

      answered =
        mark(draft(asked ++ [gm: "Which road?"], %{"carry" => part("Wary.", :gm, 2)}), :answered)

      current =
        mark(
          draft(asked ++ [player: "Call me Kit."], %{"name" => part("Kit", :player, 2)}),
          :current
        )

      {merged, 1} = Queue.merge(answered, current, length(asked))

      fields =
        %Draft{adventure_id: "tin_valley", seed_key: "k"} |> Map.from_struct() |> Map.keys()

      for key <- fields, key not in @gm_owned do
        unless key in @identity do
          refute Map.get(answered, key) == Map.get(current, key),
                 "this test must set #{key} differently on the answer and the page"
        end

        if key in @identity do
          assert Map.get(merged, key) == Map.get(current, key)
        else
          assert Map.get(merged, key) == Map.get(current, key),
                 "player field #{key} came from the answer"
        end
      end

      assert merged.parts["name"].value == "Kit"
      assert merged.parts["carry"].value == "Wary."

      assert merged.conversation.turns ==
               [gm: "Who?", player: "A miner.", gm: "Which road?", player: "Call me Kit."]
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

  # Distinct values for every player-side Draft field, so a field added later
  # fails this test until it is set here — and must still come from current.
  defp mark(draft, side) do
    tag = Atom.to_string(side)

    %{
      draft
      | name: tag,
        race: if(side == :current, do: "dwarf", else: "human"),
        class: if(side == :current, do: "thief", else: "warrior"),
        occupation: tag,
        model: if(side == :current, do: "stat_roll", else: "point_buy"),
        base_stats: %{"STR" => if(side == :current, do: 12, else: 10)},
        rolled_stats: %{"STR" => if(side == :current, do: 11, else: 8)},
        rerolls_left: if(side == :current, do: 1, else: 0),
        text_labels: %{tag => tag},
        approved: side == :current,
        race_picks: [if(side == :current, do: "DEX", else: "STR")],
        skills: %{"stealth" => if(side == :current, do: 2, else: 1)},
        edited: MapSet.new([if(side == :current, do: :skills, else: :stats)]),
        adjustments: %Adjustments.Net{stats: %{if(side == :current, do: "DEX", else: "STR") => 1}},
        declined: %{"look" => [tag]},
        reasked: if(side == :current, do: 2, else: 1),
        cleared: [tag],
        filled_at:
          if(side == :current, do: ~U[2026-12-05 08:00:00Z], else: ~U[2026-12-05 07:00:00Z])
    }
  end
end
