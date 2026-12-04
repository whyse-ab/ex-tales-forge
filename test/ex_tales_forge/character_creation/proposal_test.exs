defmodule TalesForge.CharacterCreation.ProposalTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.Proposal
  alias TalesForge.CreationGmStub
  alias TalesForge.Game.WorldCanon

  setup_all do
    %{canon: WorldCanon.load("tin_valley")}
  end

  test "a reply that fills the core is returned with its ids and paragraph", %{canon: canon} do
    assert {:ok,
            %Proposal{
              name: "Senn",
              people_id: "human",
              class_id: "none",
              origin_id: "miner",
              paragraph: "Senn came off the west road" <> _
            }} = Proposal.parse(CreationGmStub.fill(), canon)
  end

  test "a reply needs only the words, and no move", %{canon: canon} do
    assert {:ok, %Proposal{say: "Where did you come from?", people_id: nil}} =
             Proposal.parse(CreationGmStub.say(), canon)
  end

  test "text is trimmed and an empty field is nil", %{canon: canon} do
    reply = Map.merge(CreationGmStub.say(), %{"say" => "  Aye.  ", "name" => "   "})
    assert {:ok, %Proposal{say: "Aye.", name: nil}} = Proposal.parse(reply, canon)
  end

  test "a reply without a name is not rejected: Begin waits for the name part instead",
       %{canon: canon} do
    for name <- [nil, "", "   "] do
      reply = CreationGmStub.fill(%{"name" => name})
      assert {:ok, %Proposal{name: nil}} = Proposal.parse(reply, canon)
    end
  end

  describe "rejections" do
    test "an id that is not in the canon, for each kind", %{canon: canon} do
      for {key, kind} <- [{"people", "people"}, {"class", "class"}, {"origin", "origin"}] do
        reply = CreationGmStub.fill(%{key => "dragon"})
        assert Proposal.parse(reply, canon) == {:error, {:unknown_id, kind, "dragon"}}
      end
    end

    test "an id from another kind is unknown", %{canon: canon} do
      reply = CreationGmStub.fill(%{"people" => "miner"})
      assert Proposal.parse(reply, canon) == {:error, {:unknown_id, "people", "miner"}}
    end

    test "a number anywhere", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.fill(%{"str" => 16}), canon) ==
               {:error, {:numeric_key, "str"}}

      assert Proposal.parse(CreationGmStub.fill(%{"openness" => 7}), canon) ==
               {:error, {:numeric_key, "openness"}}

      assert Proposal.parse(CreationGmStub.fill(%{"name" => 7}), canon) ==
               {:error, {:numeric_key, "name"}}
    end

    test "a key that is not in the schema", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.fill(%{"stats" => "strong"}), canon) ==
               {:error, {:unknown_key, "stats"}}
    end

    test "the slip's line is not in the schema", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.fill(%{"line" => "A quiet hand."}), canon) ==
               {:error, {:unknown_key, "line"}}
    end

    test "pronouns are one of the three chips or null; anything else is rejected", %{
      canon: canon
    } do
      assert {:ok, %Proposal{pronouns: "she/her"}} =
               Proposal.parse(CreationGmStub.fill(%{"pronouns" => "she/her"}), canon)

      assert {:ok, %Proposal{pronouns: nil}} =
               Proposal.parse(CreationGmStub.fill(%{"pronouns" => nil}), canon)

      for bad <- ["she", "xe/xem", ["he/him"]] do
        assert Proposal.parse(CreationGmStub.fill(%{"pronouns" => bad}), canon) ==
                 {:error, :bad_pronouns}
      end
    end

    test "the old move and alternative keys are not in the schema", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.fill(%{"move" => "accept"}), canon) ==
               {:error, {:unknown_key, "move"}}

      assert Proposal.parse(%{"say" => "No.", "alternative" => "dwarf"}, canon) ==
               {:error, {:unknown_key, "alternative"}}
    end

    test "a reply that is missing a part is not rejected (no move, no complete-core gate)",
         %{canon: canon} do
      for key <- ["people", "class", "origin", "pronouns", "paragraph"] do
        reply = CreationGmStub.fill() |> Map.delete(key)
        assert {:ok, %Proposal{}} = Proposal.parse(reply, canon), key
      end

      bare = %{"say" => "Noted.", "appearance" => "A green cloak."}

      assert {:ok, %Proposal{name: nil, appearance: "A green cloak."}} =
               Proposal.parse(bare, canon)
    end

    test "no words, a non-text field, and a reply that is not a map", %{canon: canon} do
      assert Proposal.parse(%{}, canon) == {:error, :missing_say}
      assert Proposal.parse(%{"say" => "  "}, canon) == {:error, :missing_say}

      assert Proposal.parse(CreationGmStub.fill(%{"appearance" => ["a"]}), canon) ==
               {:error, :bad_text}

      assert Proposal.parse("accept", canon) == {:error, :not_a_map}
      assert Proposal.parse(nil, canon) == {:error, :not_a_map}
    end
  end

  describe "leanings: words, never numbers" do
    test "stat words and trait words are kept; a null is no leaning", %{canon: canon} do
      reply =
        CreationGmStub.fill(%{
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

      assert {:ok, %Proposal{leanings: %{}}} = Proposal.parse(CreationGmStub.fill(), canon)
    end

    test "an unknown word, or a trait word on a stat, is refused", %{canon: canon} do
      for {key, word} <- [
            {"str", "mighty"},
            {"str", "higher"},
            {"openness", "strong"},
            {"wis", ""}
          ] do
        assert Proposal.parse(CreationGmStub.fill(%{key => word}), canon) ==
                 {:error, :bad_leaning}
      end
    end

    test "the swap and lean of the old sealed page are unknown keys now", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.fill(%{"swap" => ["str", "wis"]}), canon) ==
               {:error, {:unknown_key, "swap"}}

      assert Proposal.parse(CreationGmStub.fill(%{"lean" => "high"}), canon) ==
               {:error, {:unknown_key, "lean"}}
    end

    test "more than two strong stats is not refused: the first two in stat order stay",
         %{canon: canon} do
      reply =
        CreationGmStub.fill(%{"cha" => "strong", "str" => "strong", "con" => "strong"})

      assert {:ok, %Proposal{leanings: leanings}} = Proposal.parse(reply, canon)
      assert leanings == %{"str" => :strong, "con" => :strong}
    end
  end

  test "reason_tag names every kind of rejection" do
    assert Proposal.reason_tag({:unknown_id, "people", "x"}) == "unknown_id:people"
    assert Proposal.reason_tag({:numeric_key, "str"}) == "numeric_key:str"
    assert Proposal.reason_tag({:unknown_key, "hp"}) == "unknown_key:hp"
    assert Proposal.reason_tag(:missing_say) == "missing_say"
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
        CreationGmStub.fill(%{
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
               Proposal.parse(CreationGmStub.fill(), canon)

      reply =
        CreationGmStub.fill(%{"appearance" => "  A green cloak.  ", "personality" => "   "})

      assert {:ok, %Proposal{appearance: "A green cloak.", personality: nil}} =
               Proposal.parse(reply, canon)
    end

    test "are cut to 300 characters on the server", %{canon: canon} do
      long = String.duplicate("a long green cloak, ", 40)
      reply = CreationGmStub.fill(%{"appearance" => long, "personality" => long})

      assert {:ok, %Proposal{appearance: appearance, personality: personality}} =
               Proposal.parse(reply, canon)

      assert String.length(appearance) <= 300 and String.length(appearance) > 280
      assert String.length(personality) <= 300
      assert String.starts_with?(appearance, "a long green cloak,")
      assert appearance == String.trim(appearance)
    end

    test "a number is rejected like anywhere else, and so is a non-string", %{canon: canon} do
      assert Proposal.parse(CreationGmStub.fill(%{"appearance" => 7}), canon) ==
               {:error, {:numeric_key, "appearance"}}

      assert Proposal.parse(CreationGmStub.fill(%{"personality" => ["wary"]}), canon) ==
               {:error, :bad_text}
    end

    test "a words-only reply may carry them", %{canon: canon} do
      reply = Map.put(CreationGmStub.say(), "personality", "Wary.")
      assert {:ok, %Proposal{personality: "Wary."}} = Proposal.parse(reply, canon)
    end
  end

  test "a reply with an unknown id is still rejected", %{canon: canon} do
    reply = %{"say" => "Noted.", "people" => "dragon"}
    assert Proposal.parse(reply, canon) == {:error, {:unknown_id, "people", "dragon"}}
  end
end
