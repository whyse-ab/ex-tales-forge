defmodule TalesForge.CharacterCreation.PartsTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.{Draft, Parts, Proposal}
  alias TalesForge.CharacterCreation.Parts.Part
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterDrafts.Term

  doctest Parts

  describe "put/3, the only writer" do
    test "the GM never replaces a part the player or a tweak set" do
      for owner <- [:player, :tweak] do
        {:ok, parts} = Parts.put(%{}, {"origin", "miner", nil}, owner)
        assert Parts.put(parts, {"origin", "soldier", nil}, :gm) == {:error, :player_set}
      end
    end

    test "the player replaces a GM part and their own; the GM replaces its own" do
      {:ok, parts} = Parts.put(%{}, {"class", "cleric", nil}, :gm)
      {:ok, parts} = Parts.put(parts, {"class", "druid", nil}, :gm)
      assert Parts.value(parts, "class") == "druid"

      {:ok, parts} =
        Parts.put(parts, {"class", "warrior", "warhammer warrior"}, {:player, 1})

      assert parts["class"] == %Part{
               value: "warrior",
               set_by: :player,
               words: "warhammer warrior",
               turn: 1
             }

      {:ok, parts} = Parts.put(parts, {"class", "ranger", nil}, {:player, 2})
      assert Parts.value(parts, "class") == "ranger"
    end

    test "nil writes nothing, so a reply that leaves a part out keeps it" do
      {:ok, parts} = Parts.put(%{}, {"people", "dwarf", nil}, :player)
      assert Parts.put(parts, {"people", nil, nil}, :player) == {:ok, parts}
      assert Parts.put(parts, {"people", nil, nil}, :gm) == {:ok, parts}
    end

    test "put_all skips the refused writes and keeps the rest" do
      {:ok, parts} = Parts.put(%{}, {"origin", "miner", nil}, :player)

      parts =
        Parts.put_all(parts, [{"origin", "soldier", nil}, {"name", "Torv", nil}], {:gm, 3})

      assert Parts.value(parts, "origin") == "miner"
      assert parts["name"].set_by == :gm and parts["name"].turn == 3
    end
  end

  test "core? needs people, class and origin; ready? also needs a name" do
    parts =
      Parts.put_all(%{}, [{"people", "dwarf", nil}, {"class", "warrior", nil}], {:player, 1})

    assert Parts.missing_core(parts) == ["origin"]
    refute Parts.core?(parts)

    parts = Parts.put_all(parts, [{"origin", "miner", "ex-miner"}], {:player, 2})
    assert Parts.core?(parts)
    refute Parts.ready?(parts)

    assert Parts.ready?(Parts.put_all(parts, [{"name", "Torv", nil}], {:gm, 3}))
  end

  test "leanings come from the parts, cut to two strong and two weak" do
    writes = for s <- ~w(str dex con int), do: {s, :strong, nil}
    parts = Parts.put_all(%{}, writes ++ [{"openness", :lower, nil}], {:gm, 1})
    assert Parts.leanings(parts) == %{"str" => :strong, "dex" => :strong, "openness" => :lower}
  end

  test "a GM reply's writes: its ids, name and leanings" do
    proposal = %Proposal{
      move: :ask,
      say: "?",
      people_id: "dwarf",
      class_id: "warrior",
      leanings: %{"str" => :strong}
    }

    assert {"people", "dwarf", nil} in Parts.writes(proposal)
    assert {"str", :strong, nil} in Parts.writes(proposal)
    assert {"origin", nil, nil} in Parts.writes(proposal)
  end

  test "a draft agreed before parts existed opens with the agreement as GM parts" do
    agreed = %Proposal{
      move: :accept,
      say: "x",
      name: "Senn",
      people_id: "human",
      class_id: "none",
      origin_id: "miner",
      line: "l",
      paragraph: "p",
      leanings: %{"wis" => :strong}
    }

    # A conversation as it was stored before this version: with an `agreed` key.
    talk = Map.put(Conversation.new("tin_valley"), :agreed, agreed)

    old =
      Map.delete(%Draft{adventure_id: "tin_valley", seed_key: "k", conversation: talk}, :parts)

    {:ok, draft} = Term.open(:erlang.term_to_binary(old), "tin_valley")
    assert Parts.ready?(draft.parts)
    assert draft.parts["origin"].set_by == :gm
    assert Parts.leanings(draft.parts) == %{"wis" => :strong}
    assert Parts.value(draft.parts, "paragraph") == "p"
    refute Map.has_key?(draft.conversation, :agreed)
    assert %Part{value: "miner"} = draft.parts["origin"]
  end

  test "parts stored as plain maps (#729 drafts) open as Part structs, and Begin still works" do
    plain = %{
      "name" => %{value: "Torv", set_by: :player, words: "Torv", turn: 1},
      "people" => %{value: "dwarf", set_by: :player, words: "dwarven", turn: 1},
      "class" => %{value: "warrior", set_by: :player, words: nil, turn: 1},
      "origin" => %{value: "miner", set_by: :player, words: "ex-miner", turn: 2}
    }

    {:ok, talk} = Conversation.player_says(Conversation.new("tin_valley"), "A dwarf.")
    old = %Draft{adventure_id: "tin_valley", seed_key: "k", conversation: talk, parts: plain}
    {:ok, draft} = Term.open(:erlang.term_to_binary(old), "tin_valley")

    assert draft.parts["origin"] == %Part{
             value: "miner",
             set_by: :player,
             words: "ex-miner",
             turn: 2
           }

    assert Enum.all?(Map.values(draft.parts), &is_struct(&1, Part))
    assert Parts.ready?(draft.parts)
  end

  test "Agreed is gone: the parts are the only state, and a conversation has no agreed key" do
    refute Code.ensure_loaded?(TalesForge.CharacterCreation.Agreed)
    refute Map.has_key?(Conversation.new("tin_valley"), :agreed)
  end
end
