defmodule TalesForge.Characters.Creation.PartsTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation.{Draft, Parts, Proposal}
  alias TalesForge.Characters.Creation.Parts.Part
  alias TalesForge.Characters.Creation.Conversation
  alias TalesForge.Characters.Drafts.Term

  doctest Parts
  doctest TalesForge.Characters.Creation.Conversation.QuotedText

  describe "put/3 writes the parts map" do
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

  test "core? needs people, class and origin; ready? also needs a name and a sex" do
    parts =
      Parts.put_all(%{}, [{"people", "dwarf", nil}, {"class", "warrior", nil}], {:player, 1})

    assert Parts.missing_core(parts) == ["origin"]
    refute Parts.core?(parts)

    parts = Parts.put_all(parts, [{"origin", "miner", "ex-miner"}], {:player, 2})
    assert Parts.core?(parts)
    refute Parts.ready?(parts)
    refute Parts.named?(parts)

    named = Parts.put_all(parts, [{"name", "Torv", nil}], {:gm, 3})
    assert Parts.named?(named)
    refute Parts.ready?(named)

    assert Parts.ready?(Parts.put_all(named, [{"sex", "female", nil}], {:player, 4}))
  end

  test "leanings come from the parts, cut to two strong and two weak" do
    writes = for s <- ~w(str dex con int), do: {s, :strong, nil}
    parts = Parts.put_all(%{}, writes ++ [{"openness", :lower, nil}], {:gm, 1})
    assert Parts.leanings(parts) == %{"str" => :strong, "dex" => :strong, "openness" => :lower}
  end

  test "a GM reply's writes: its name and leanings, never a people, class or origin" do
    proposal = %Proposal{say: "?", name: "Senn", leanings: %{"str" => :strong}}
    writes = Parts.writes(proposal)

    assert {"name", "Senn", nil} in writes
    assert {"str", :strong, nil} in writes
    refute Enum.any?(writes, fn {key, _, _} -> key in ~w(people class origin) end)
  end

  test "a blank player edit clears a part; the GM cannot clear" do
    parts = Parts.put_all(%{}, [{"origin", "miner", nil}], {:gm, 1})
    assert {:ok, ^parts} = Parts.put(parts, {"origin", :clear, nil}, {:gm, 2})
    assert {:ok, cleared} = Parts.put(parts, {"origin", :clear, nil}, {:player, 2})
    refute Map.has_key?(cleared, "origin")
  end

  test "a draft agreed before parts existed opens with the agreement as GM parts" do
    # An agreement as it was stored then, with the ids the GM no longer sends.
    agreed =
      %Proposal{say: "x", name: "Senn", paragraph: "p", leanings: %{"wis" => :strong}}
      |> Map.merge(%{people_id: "human", class_id: "none", origin_id: "miner"})

    # A conversation as it was stored before this version: with an `agreed` key.
    talk = Map.put(Conversation.new("tin_valley"), :agreed, agreed)

    old =
      Map.delete(%Draft{adventure_id: "tin_valley", seed_key: "k", conversation: talk}, :parts)

    {:ok, draft} = Term.open(:erlang.term_to_binary(old), "tin_valley")
    assert Parts.named?(draft.parts)
    # A draft from before the sex part has none: the player picks it to begin.
    refute Parts.ready?(draft.parts)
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
    assert Parts.named?(draft.parts)
    refute Parts.ready?(draft.parts)
    assert Parts.ready?(Parts.put_all(draft.parts, [{"sex", "male", nil}], {:player, 3}))
  end

  describe "a draft stored with the old slip (before slice 5)" do
    # The slip as it was stored: a struct the code no longer has. Stored keeps
    # its name, so the `:safe` decode in Term.open still knows the atom.
    defp old_slip(fields) do
      Map.merge(
        %{__struct__: Parts.OldSlip.name(), name: "Senn", origin: "Miner", line: nil},
        Map.new(fields)
      )
    end

    defp open_with_slip(parts, slip) do
      talk = Map.put(Conversation.new("tin_valley"), :slip, slip)
      old = %Draft{adventure_id: "tin_valley", seed_key: "k", conversation: talk, parts: parts}
      {:ok, draft} = Term.open(:erlang.term_to_binary(old), "tin_valley")
      draft
    end

    test "opens with the slip's look, carry and line as GM parts, and no slip key" do
      slip =
        old_slip(appearance: "A green cloak.", personality: "Wary.", line: "A quiet hand.")

      draft = open_with_slip(%{}, slip)

      assert %Part{value: "A green cloak.", set_by: :gm} = draft.parts["look"]
      assert %Part{value: "Wary.", set_by: :gm} = draft.parts["carry"]
      assert %Part{value: "A quiet hand.", set_by: :gm} = draft.parts["paragraph"]
      refute Map.has_key?(draft.conversation, :slip)
    end

    test "a later GM fill replaces a migrated part, because it is the GM's" do
      draft = open_with_slip(%{}, old_slip(appearance: "A green cloak.", personality: nil))

      assert {:ok, parts} = Parts.put(draft.parts, {"look", "A red hood.", nil}, {:gm, 3})
      assert %Part{value: "A red hood.", set_by: :gm, turn: 3} = parts["look"]
      refute Map.has_key?(parts, "carry")
    end

    test "a part the player typed stays the player's: the slip never fills it and the GM never replaces it" do
      typed = %{"look" => %Part{value: "Tall.", set_by: :player, words: "Tall.", turn: 2}}
      draft = open_with_slip(typed, old_slip(appearance: "A green cloak.", personality: "Wary."))

      assert draft.parts["look"] == typed["look"]
      assert draft.parts["carry"].set_by == :gm

      assert Parts.put(draft.parts, {"look", "A red hood.", nil}, {:gm, 3}) ==
               {:error, :player_set}

      # Typed in place after the upgrade: the same rule, through the same writer.
      {:ok, draft} = TalesForge.Characters.Creation.Edit.put(draft, "carry", "Loud.")
      assert %Part{value: "Loud.", set_by: :player} = draft.parts["carry"]
      assert Parts.put_all(draft.parts, [{"carry", "Wary.", nil}], {:gm, 4}) == draft.parts
    end
  end

  test "Agreed and the slip are gone: the parts are the only state" do
    refute Code.ensure_loaded?(TalesForge.Characters.Creation.Agreed)
    refute Code.ensure_loaded?(Parts.OldSlip.name())
    refute Map.has_key?(Conversation.new("tin_valley"), :slip)
    refute Map.has_key?(Conversation.new("tin_valley"), :agreed)
  end
end
