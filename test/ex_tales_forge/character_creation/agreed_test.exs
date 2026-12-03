defmodule TalesForge.CharacterCreation.AgreedTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.{Agreed, Proposal}

  defp accept(fields \\ []) do
    base = %Proposal{
      move: :accept,
      say: "Written.",
      name: "Senn",
      people_id: "human",
      class_id: "none",
      origin_id: "miner",
      line: "A quiet hand.",
      paragraph: "Senn came off the west road."
    }

    struct!(base, fields)
  end

  test "the first accept is the agreement" do
    p = accept()
    assert Agreed.merge(nil, p) == p
  end

  test "a later accept fills what it leaves out from the agreement, and replaces what it sets" do
    agreed = accept(appearance: "A green cloak.")

    later =
      accept(name: nil, people_id: nil, paragraph: "Senn, in a cloak.", personality: "Wary.")

    merged = Agreed.merge(agreed, later)

    assert merged.name == "Senn" and merged.people_id == "human"
    assert merged.paragraph == "Senn, in a cloak."
    assert merged.appearance == "A green cloak."
    assert merged.personality == "Wary."
    assert merged.say == later.say
  end

  test "a change of mind in a field replaces it" do
    merged = Agreed.merge(accept(), accept(class_id: "warrior"))
    assert merged.class_id == "warrior"
  end

  test "a reply that is not an accept leaves the agreement as it was" do
    agreed = accept()
    assert Agreed.merge(agreed, %Proposal{move: :ask, say: "Which?"}) == agreed
    assert Agreed.merge(agreed, %Proposal{move: :refuse, say: "No."}) == agreed
    assert Agreed.merge(nil, %Proposal{move: :ask, say: "Which?"}) == nil
  end

  test "complete? needs the whole core, not the cues" do
    assert Agreed.complete?(accept())

    for field <- ~w(name people_id class_id origin_id line paragraph)a do
      refute Agreed.complete?(accept([{field, nil}]))
    end
  end

  describe "leanings" do
    test "a later accept with a null leaning keeps the agreed one; a later word replaces it" do
      agreed = accept(leanings: %{"str" => :strong, "openness" => :higher})

      kept = Agreed.merge(agreed, accept(leanings: %{}))
      assert kept.leanings == %{"str" => :strong, "openness" => :higher}

      for key <- ~w(str dex con int wis cha) do
        merged = Agreed.merge(accept(leanings: %{key => :weak}), accept(leanings: %{}))
        assert merged.leanings == %{key => :weak}, "#{key} was dropped"
      end

      for key <- ~w(openness conscientiousness extraversion agreeableness neuroticism) do
        merged = Agreed.merge(accept(leanings: %{key => :lower}), accept(leanings: %{}))
        assert merged.leanings == %{key => :lower}, "#{key} was dropped"
      end

      replaced = Agreed.merge(agreed, accept(leanings: %{"str" => :weak, "cha" => :weak}))
      assert replaced.leanings == %{"str" => :weak, "cha" => :weak, "openness" => :higher}
    end

    test "ask and refuse keep the leanings" do
      agreed = accept(leanings: %{"dex" => :strong})
      assert Agreed.merge(agreed, %Proposal{move: :ask, say: "?"}) == agreed
    end

    test "an agreement stored before leanings existed merges as none" do
      old = agreed_without_leanings()
      merged = Agreed.merge(old, accept(leanings: %{"wis" => :strong}))
      assert merged.leanings == %{"wis" => :strong}
    end

    test "leanings are not part of the core" do
      assert Agreed.complete?(accept())
    end
  end

  defp agreed_without_leanings, do: Map.delete(accept(), :leanings)
end
