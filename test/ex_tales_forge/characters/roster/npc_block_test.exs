defmodule TalesForge.Characters.Roster.NpcBlockTest do
  @moduledoc "#1094 (decision 0081): the NPC block shows stock prices in the fewest coins."
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Person
  alias TalesForge.Characters.Roster.NpcBlock

  test "the block for Brenna shows the room for 3 silver and no raw copper" do
    brenna = %Person{
      npc_id: "innkeep",
      personality: %{"name" => "Brenna Holt"},
      runtime_state: %{}
    }

    room = %{
      "id" => "room_night",
      "name" => "Room for the night",
      "price_copper" => 30,
      "quantity" => 1
    }

    block = NpcBlock.of(brenna, 0, stock: %{"innkeep" => [room]})

    assert [%{"name" => "Room for the night", "price" => "3 silver"}] = block["inventory"]
    text = Jason.encode!(block)
    refute text =~ "price_copper"
    refute text =~ "30"
  end
end
