defmodule TalesForge.CharacterCreation.ProposalTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.Proposal
  alias TalesForge.CreationGmStub
  alias TalesForge.Game.WorldCanon

  setup_all do
    %{canon: WorldCanon.load("tin_valley")}
  end

  test "a complete accept is returned with its ids and paragraph", %{canon: canon} do
    assert {:ok,
            %Proposal{
              move: :accept,
              name: "Senn",
              people_id: "human",
              class_id: "none",
              origin_id: "miner",
              line: "A quiet hand off the west road.",
              paragraph: "Senn came off the west road" <> _
            }} = Proposal.parse(CreationGmStub.accept(), canon)
  end

  test "an ask needs only the words", %{canon: canon} do
    assert {:ok, %Proposal{move: :ask, say: "Where did you come from?", people_id: nil}} =
             Proposal.parse(CreationGmStub.ask(), canon)
  end

  test "a refuse names one alternative from the canon", %{canon: canon} do
    reply = %{
      "move" => "refuse",
      "say" => "Not here. A dwarf, perhaps?",
      "alternative" => "dwarf"
    }

    assert {:ok, %Proposal{move: :refuse, alternative: "dwarf"}} = Proposal.parse(reply, canon)
  end

  test "text is trimmed and an empty field is nil", %{canon: canon} do
    reply = Map.merge(CreationGmStub.ask(), %{"say" => "  Aye.  ", "name" => "   "})
    assert {:ok, %Proposal{say: "Aye.", name: nil}} = Proposal.parse(reply, canon)
  end

  test "an accept needs a name; a nameless accept is rejected", %{canon: canon} do
    for name <- [nil, "", "   "] do
      reply = CreationGmStub.accept(%{"name" => name})
      assert Proposal.parse(reply, canon) == {:error, :incomplete_accept}
    end
  end

  describe "rejections" do
    test "an id that is not in the canon, for each kind", %{canon: canon} do
      for {key, kind} <- [{"people", "people"}, {"class", "class"}, {"origin", "origin"}] do
        reply = CreationGmStub.accept(%{key => "dragon"})
        assert Proposal.parse(reply, canon) == {:error, {:unknown_id, kind, "dragon"}}
      end
    end

    test "an id from another kind is unknown", %{canon: canon} do
      reply = CreationGmStub.accept(%{"people" => "miner"})
      assert Proposal.parse(reply, canon) == {:error, {:unknown_id, "people", "miner"}}
    end

    test "a number anywhere", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.accept(%{"str" => 16}), canon) ==
               {:error, {:numeric_key, "str"}}

      assert Proposal.parse(CreationGmStub.accept(%{"swap" => ["str", 2]}), canon) ==
               {:error, {:numeric_key, "swap"}}

      assert Proposal.parse(CreationGmStub.accept(%{"name" => 7}), canon) ==
               {:error, {:numeric_key, "name"}}
    end

    test "a key that is not in the schema", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.accept(%{"stats" => "strong"}), canon) ==
               {:error, {:unknown_key, "stats"}}
    end

    test "a refuse without an alternative, or with one that is not canon", %{canon: canon} do
      assert Proposal.parse(%{"move" => "refuse", "say" => "No."}, canon) ==
               {:error, :refuse_without_alternative}

      assert Proposal.parse(%{"move" => "refuse", "say" => "No.", "alternative" => "lich"}, canon) ==
               {:error, {:unknown_id, "alternative", "lich"}}
    end

    test "an accept that is missing a part", %{canon: canon} do
      for key <- ["people", "class", "origin", "line", "paragraph"] do
        reply = CreationGmStub.accept() |> Map.delete(key)
        assert Proposal.parse(reply, canon) == {:error, :incomplete_accept}, key
      end
    end

    test "a bad move, no words, a non-text field, and a reply that is not a map", %{canon: canon} do
      assert Proposal.parse(%{"move" => "shout", "say" => "x"}, canon) == {:error, :bad_move}
      assert Proposal.parse(%{"say" => "x"}, canon) == {:error, :bad_move}
      assert Proposal.parse(%{"move" => "ask"}, canon) == {:error, :missing_say}
      assert Proposal.parse(%{"move" => "ask", "say" => "  "}, canon) == {:error, :missing_say}

      assert Proposal.parse(CreationGmStub.accept(%{"line" => ["a"]}), canon) ==
               {:error, :bad_text}

      assert Proposal.parse("accept", canon) == {:error, :not_a_map}
      assert Proposal.parse(nil, canon) == {:error, :not_a_map}
    end
  end

  describe "swap and lean (reserved for the sealed page)" do
    test "two different stat ids and high or low are kept", %{canon: canon} do
      reply = CreationGmStub.accept(%{"swap" => ["str", "wis"], "lean" => "high"})
      assert {:ok, %Proposal{swap: ["str", "wis"], lean: :high}} = Proposal.parse(reply, canon)

      reply = CreationGmStub.accept(%{"lean" => "low"})
      assert {:ok, %Proposal{swap: nil, lean: :low}} = Proposal.parse(reply, canon)
    end

    test "anything else is rejected", %{canon: canon} do
      for swap <- [["str"], ["str", "str"], ["str", "luck"], "str", ["STR", "WIS"]] do
        assert Proposal.parse(CreationGmStub.accept(%{"swap" => swap}), canon) ==
                 {:error, :bad_swap}
      end

      assert Proposal.parse(CreationGmStub.accept(%{"lean" => "middling"}), canon) ==
               {:error, :bad_lean}
    end
  end

  test "reason_tag names every kind of rejection" do
    assert Proposal.reason_tag({:unknown_id, "people", "x"}) == "unknown_id:people"
    assert Proposal.reason_tag({:numeric_key, "str"}) == "numeric_key:str"
    assert Proposal.reason_tag({:unknown_key, "hp"}) == "unknown_key:hp"
    assert Proposal.reason_tag(:refuse_without_alternative) == "refuse_without_alternative"
    assert Proposal.reason_tag({:adapter_error, :timeout}) == "adapter_error"
    assert Proposal.reason_tag({:timeout, 5}) == "unknown"
  end

  test "every shipped pack's canon takes the stub's accept for its first entries" do
    for id <- ["tin_valley", "crossroads_ledger"] do
      canon = WorldCanon.load(id)
      [people | _] = canon.peoples
      [class | _] = canon.classes
      [origin | _] = canon.origins

      reply =
        CreationGmStub.accept(%{
          "people" => people.id,
          "class" => class.id,
          "origin" => origin.id
        })

      assert {:ok, %Proposal{}} = Proposal.parse(reply, canon)
    end
  end
end
