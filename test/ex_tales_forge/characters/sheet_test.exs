defmodule TalesForge.Characters.SheetTest do
  @moduledoc "#1138: the NPC Actor sheet has one inventory with the items for sale."
  use TalesForge.DataCase, async: true

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Characters
  alias TalesForge.Game.Sessions

  @smith Ids.character_ids(Ids.session_features())
         |> Enum.find(
           &(Ids.character(&1, Ids.session_features())["default_location_id"] ==
               Ids.place_id_called("the forge"))
         )

  @stock %{
    @smith => [
      %{"id" => "short_sword", "name" => "Short Sword", "price_copper" => 60, "quantity" => 1}
    ]
  }

  defp sheet(session, inventory) do
    "## You\n" <> json =
      Characters.sheet(session.id, @smith, stock: @stock, inventory: inventory)

    Jason.decode!(json)
  end

  test "Brask's sheet lists the short sword for 6 silver in its one inventory" do
    {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})
    sheet = sheet(session, [])

    assert sheet["inventory"] == [
             %{
               "id" => "short_sword",
               "name" => "Short Sword",
               "quantity" => 1,
               "price" => "6 silver"
             }
           ]

    refute Map.has_key?(sheet, "stock")
  end

  test "carried items and items for sale are in the same inventory" do
    {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})
    sheet = sheet(session, [%{name: "Hammer", quantity: 1}])

    assert [
             %{"name" => "Hammer", "quantity" => 1},
             %{"name" => "Short Sword", "price" => "6 silver"}
           ] =
             sheet["inventory"]
  end
end
