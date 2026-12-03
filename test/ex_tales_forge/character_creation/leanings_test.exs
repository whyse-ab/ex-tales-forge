defmodule TalesForge.CharacterCreation.LeaningsTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.Leanings

  test "the keys are the six stats and the five OCEAN traits" do
    assert Leanings.keys() ==
             ~w(str dex con int wis cha openness conscientiousness extraversion agreeableness neuroticism)
  end

  test "parse keeps known words, skips nulls and refuses anything else" do
    assert Leanings.parse(%{"str" => "strong", "dex" => nil, "openness" => "lower"}) ==
             {:ok, %{"str" => :strong, "openness" => :lower}}

    assert Leanings.parse(%{}) == {:ok, %{}}
    assert Leanings.parse(%{"str" => "high"}) == {:error, :bad_leaning}
    assert Leanings.parse(%{"agreeableness" => "weak"}) == {:error, :bad_leaning}
    assert Leanings.parse(%{"con" => ["strong"]}) == {:error, :bad_leaning}
  end

  test "clamp keeps at most two strong and two weak, the first in stat order; traits are not capped" do
    all_strong = Map.new(~w(str dex con int wis cha), &{&1, :strong})
    assert Leanings.clamp(all_strong) == %{"str" => :strong, "dex" => :strong}

    mixed = %{"cha" => :weak, "wis" => :weak, "int" => :weak, "str" => :strong}
    assert Leanings.clamp(mixed) == %{"int" => :weak, "wis" => :weak, "str" => :strong}

    traits =
      Map.new(
        ~w(openness conscientiousness extraversion agreeableness neuroticism),
        &{&1, :higher}
      )

    assert Leanings.clamp(traits) == traits
  end

  test "merge: a later word replaces, a missing word is kept, and the cap still holds" do
    agreed = %{"str" => :strong, "openness" => :higher}

    assert Leanings.merge(agreed, %{}) == agreed
    assert Leanings.merge(agreed, nil) == agreed
    assert Leanings.merge(nil, %{"cha" => :weak}) == %{"cha" => :weak}
    assert Leanings.merge(agreed, %{"str" => :weak}) == %{"str" => :weak, "openness" => :higher}

    three = Leanings.merge(%{"str" => :strong, "dex" => :strong}, %{"con" => :strong})
    assert three == %{"str" => :strong, "dex" => :strong}
  end

  test "describe gives the leanings as words for the table note" do
    assert Leanings.describe(nil) == "none yet"
    assert Leanings.describe(%{}) == "none yet"

    assert Leanings.describe(%{"neuroticism" => :lower, "str" => :strong}) ==
             "str strong, neuroticism lower"
  end
end
