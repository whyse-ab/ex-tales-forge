defmodule TalesForge.Game.Chronicle.Start.AdventureTest do
  @moduledoc "#1205: the start books the adventure id on the features fact and the character aliases on the traits fact."
  use TalesForge.DataCase, async: true

  alias TalesForge.Game.Chronicle.Start.Adventure
  alias TalesForge.Game.Sessions

  @places [
    %{"fact" => "features", "features" => ["rain"]},
    %{"fact" => "place", "id" => "bar", "name" => "Bar"}
  ]

  describe "put_id/2" do
    test "books the adventure id of the game on the features fact" do
      {:ok, game} = Sessions.create_session(%{name: "Start", adventure_id: "tin_valley"})

      assert Adventure.put_id(@places, game.id) == [
               %{"fact" => "features", "features" => ["rain"], "adventure_id" => "tin_valley"},
               %{"fact" => "place", "id" => "bar", "name" => "Bar"}
             ]
    end

    test "leaves the facts as they are when the game has no adventure id" do
      assert Adventure.put_id(@places, Ecto.UUID.generate()) == @places
    end
  end

  describe "put_aliases/2" do
    @traits %{"fact" => "traits", "who" => "vex", "occupation" => "netrunner"}

    test "copies the aliases of the character definition onto the traits fact" do
      assert Adventure.put_aliases(@traits, %{"aliases" => ["Ghost of Sector 7"]}) ==
               Map.put(@traits, "aliases", ["Ghost of Sector 7"])
    end

    test "leaves the traits fact as it is when the definition has no aliases" do
      assert Adventure.put_aliases(@traits, %{}) == @traits
      assert Adventure.put_aliases(@traits, %{"aliases" => []}) == @traits
    end
  end
end
