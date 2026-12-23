defmodule TalesForge.World.WorldsTest do
  use ExUnit.Case, async: true

  alias TalesForge.World.Worlds

  test "list/0 loads the shipped worlds sorted by order" do
    worlds = Worlds.list()

    assert Enum.map(worlds, &{&1.id, &1.name, &1.status, &1.order}) == [
             {"merovingia", "Merovingia", :playable, 1},
             {"london_1888", "London, 1888", :coming_soon, 2}
           ]

    [merovingia, london] = worlds
    assert merovingia.tag == "LOW-MAGIC FRONTIER"
    assert merovingia.eyebrow == "WORLD · MEROVINGIA"
    assert merovingia.pills == ["Rare, costly magic", "Human factions", "Hard choices"]
    assert merovingia.cover_image == "/images/prologue/tin_valley/the_narrows.webp"
    assert merovingia.banner_image == "/images/prologue/tin_valley/the_narrows.webp"

    assert london.tag == "VICTORIAN GOTHIC HORROR"
    assert london.cover_image == "/images/worlds/london_1888.webp"

    assert File.exists?(
             Path.join(:code.priv_dir(:ex_tales_forge), "static" <> london.cover_image)
           )

    assert london.badge_label == "COMING SOON"
  end

  test "fetch/1 finds known worlds and rejects unknown or malformed ids" do
    assert {:ok, %Worlds{id: "merovingia", status: :playable}} = Worlds.fetch("merovingia")
    assert {:ok, %Worlds{id: "london_1888", status: :coming_soon}} = Worlds.fetch("london_1888")

    for bad <- ["nope", "../merovingia", "Merovingia", "", nil, :merovingia] do
      assert Worlds.fetch(bad) == :error
    end
  end

  test "id?/1 accepts plain world ids and rejects anything else" do
    assert Worlds.id?("merovingia")
    assert Worlds.id?("london_1888")

    for bad <- ["", "../x", "a/b", "Merovingia", "a b", nil, :merovingia] do
      refute Worlds.id?(bad)
    end
  end
end
