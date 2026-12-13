defmodule TalesForge.Turn.NoticeTest do
  use ExUnit.Case, async: true

  alias TalesForge.Turn.Notice.Detail

  doctest Detail

  test "a front fact with a notice field needs the skill and the level" do
    world = %{
      "front_facts" => [
        %{
          "text" => "One pin is stuck.",
          "notice" => %{"skill" => "lockpicking", "min_level" => "high"}
        }
      ]
    }

    assert Detail.details(world, "lockpicking", :high) == ["One pin is stuck."]
    assert Detail.details(world, "lockpicking", :medium) == []
    assert Detail.details(world, "insight", :high) == []
  end

  test "only present NPCs give details, and no detail is made up" do
    world = %{
      "present_npcs" => [],
      "npc_profiles" => [%{"id" => "innkeep", "name" => "Brenna", "concern_focus" => "x"}]
    }

    assert Detail.details(world, "insight", :high) == []
    assert Detail.details(%{}, "insight", :high) == []
  end
end
