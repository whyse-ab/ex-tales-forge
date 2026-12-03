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

      assert Proposal.parse(CreationGmStub.accept(%{"openness" => 7}), canon) ==
               {:error, {:numeric_key, "openness"}}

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

  describe "leanings: words, never numbers" do
    test "stat words and trait words are kept; a null is no leaning", %{canon: canon} do
      reply =
        CreationGmStub.accept(%{
          "str" => "strong",
          "cha" => "weak",
          "dex" => nil,
          "openness" => "higher",
          "neuroticism" => "lower"
        })

      assert {:ok, %Proposal{leanings: leanings}} = Proposal.parse(reply, canon)

      assert leanings == %{
               "str" => :strong,
               "cha" => :weak,
               "openness" => :higher,
               "neuroticism" => :lower
             }

      assert {:ok, %Proposal{leanings: %{}}} = Proposal.parse(CreationGmStub.accept(), canon)
    end

    test "an unknown word, or a trait word on a stat, is refused", %{canon: canon} do
      for {key, word} <- [
            {"str", "mighty"},
            {"str", "higher"},
            {"openness", "strong"},
            {"wis", ""}
          ] do
        assert Proposal.parse(CreationGmStub.accept(%{key => word}), canon) ==
                 {:error, :bad_leaning}
      end
    end

    test "the swap and lean of the old sealed page are unknown keys now", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.accept(%{"swap" => ["str", "wis"]}), canon) ==
               {:error, {:unknown_key, "swap"}}

      assert Proposal.parse(CreationGmStub.accept(%{"lean" => "high"}), canon) ==
               {:error, {:unknown_key, "lean"}}
    end

    test "more than two strong stats is not refused: the first two in stat order stay",
         %{canon: canon} do
      reply =
        CreationGmStub.accept(%{"cha" => "strong", "str" => "strong", "con" => "strong"})

      assert {:ok, %Proposal{leanings: leanings}} = Proposal.parse(reply, canon)
      assert leanings == %{"str" => :strong, "con" => :strong}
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

  describe "appearance and personality" do
    test "are optional prose, trimmed, and nil when missing or blank", %{canon: canon} do
      assert {:ok, %Proposal{appearance: nil, personality: nil}} =
               Proposal.parse(CreationGmStub.accept(), canon)

      reply =
        CreationGmStub.accept(%{"appearance" => "  A green cloak.  ", "personality" => "   "})

      assert {:ok, %Proposal{appearance: "A green cloak.", personality: nil}} =
               Proposal.parse(reply, canon)
    end

    test "are cut to 300 characters on the server", %{canon: canon} do
      long = String.duplicate("a long green cloak, ", 40)
      reply = CreationGmStub.accept(%{"appearance" => long, "personality" => long})

      assert {:ok, %Proposal{appearance: appearance, personality: personality}} =
               Proposal.parse(reply, canon)

      assert String.length(appearance) <= 300 and String.length(appearance) > 280
      assert String.length(personality) <= 300
      assert String.starts_with?(appearance, "a long green cloak,")
      assert appearance == String.trim(appearance)
    end

    test "a number is rejected like anywhere else, and so is a non-string", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.accept(%{"appearance" => 7}), canon) ==
               {:error, {:numeric_key, "appearance"}}

      assert Proposal.parse(CreationGmStub.accept(%{"personality" => ["wary"]}), canon) ==
               {:error, :bad_text}
    end

    test "an ask may carry them", %{canon: canon} do
      reply = Map.put(CreationGmStub.ask(), "personality", "Wary.")
      assert {:ok, %Proposal{move: :ask, personality: "Wary."}} = Proposal.parse(reply, canon)
    end
  end

  describe "parse/3 with what is already agreed" do
    test "a later accept may leave out any field of the core that is agreed", %{canon: canon} do
      {:ok, agreed} = Proposal.parse(CreationGmStub.accept(), canon)
      bare = %{"move" => "accept", "say" => "Noted.", "appearance" => "A green cloak."}

      assert {:ok, %Proposal{name: nil, appearance: "A green cloak."}} =
               Proposal.parse(bare, canon, agreed)

      assert Proposal.parse(bare, canon) == {:error, :incomplete_accept}
    end

    test "an agreement that lacks a field does not complete a reply that lacks it too",
         %{canon: canon} do
      {:ok, agreed} = Proposal.parse(CreationGmStub.accept(), canon)
      partial = %{agreed | people_id: nil}
      bare = %{"move" => "accept", "say" => "Noted."}

      assert Proposal.parse(bare, canon, partial) == {:error, :incomplete_accept}
    end

    test "an unknown id is still rejected", %{canon: canon} do
      {:ok, agreed} = Proposal.parse(CreationGmStub.accept(), canon)
      reply = %{"move" => "accept", "say" => "Noted.", "people" => "dragon"}

      assert Proposal.parse(reply, canon, agreed) == {:error, {:unknown_id, "people", "dragon"}}
    end
  end
end
