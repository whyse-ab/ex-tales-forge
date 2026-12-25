defmodule TalesForge.Characters.Roster.BlockTest do
  @moduledoc "#1094 (decision 0081): the NPC block shows stock prices in the fewest coins."
  use ExUnit.Case, async: true

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Characters.Person
  alias TalesForge.Characters.Roster.Block

  @keeper Ids.keeper_id()

  test "the block for Brenna shows the room for 3 silver and no raw copper" do
    brenna = %Person{
      npc_id: @keeper,
      personality: %{"name" => "Brenna Holt"},
      runtime_state: %{}
    }

    room = %{
      "id" => "room_night",
      "name" => "Room for the night",
      "price_copper" => 30,
      "quantity" => 1
    }

    block = Block.of(brenna, 0, stock: %{@keeper => [room]})

    assert [%{"name" => "Room for the night", "price" => "3 silver"}] = block["inventory"]
    text = Jason.encode!(block)
    refute text =~ "price_copper"
    refute text =~ "30"
  end
end
