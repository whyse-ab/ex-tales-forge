defmodule TalesForge.VisualsTest do
  use ExUnit.Case, async: true

  alias TalesForge.Visuals

  @tag :tmp_dir
  test "place_image_url returns served URL when file exists and nil when absent", %{tmp_dir: dir} do
    assert Visuals.place_image_url("tin_valley", "valley_inn", images_dir: dir) == nil

    path = Path.join([dir, "places", "tin_valley", "valley_inn.jpg"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "jpg")

    assert Visuals.place_image_url("tin_valley", "valley_inn", images_dir: dir) ==
             "/images/places/tin_valley/valley_inn.jpg"
  end

  @tag :tmp_dir
  test "place_image_url checks extensions in order .webp, .jpg, .jpeg, .png", %{tmp_dir: dir} do
    place_dir = Path.join([dir, "places", "tin_valley"])
    File.mkdir_p!(place_dir)

    File.write!(Path.join(place_dir, "valley_inn.png"), "png")

    assert Visuals.place_image_url("tin_valley", "valley_inn", images_dir: dir) ==
             "/images/places/tin_valley/valley_inn.png"

    File.write!(Path.join(place_dir, "valley_inn.jpeg"), "jpeg")

    assert Visuals.place_image_url("tin_valley", "valley_inn", images_dir: dir) ==
             "/images/places/tin_valley/valley_inn.jpeg"

    File.write!(Path.join(place_dir, "valley_inn.jpg"), "jpg")

    assert Visuals.place_image_url("tin_valley", "valley_inn", images_dir: dir) ==
             "/images/places/tin_valley/valley_inn.jpg"

    File.write!(Path.join(place_dir, "valley_inn.webp"), "webp")

    assert Visuals.place_image_url("tin_valley", "valley_inn", images_dir: dir) ==
             "/images/places/tin_valley/valley_inn.webp"
  end

  @tag :tmp_dir
  test "portrait_url returns served URL with extension precedence and nil when absent", %{
    tmp_dir: dir
  } do
    assert Visuals.portrait_url("tin_valley", "elin_harrow", images_dir: dir) == nil

    char_dir = Path.join([dir, "characters", "tin_valley"])
    File.mkdir_p!(char_dir)

    File.write!(Path.join(char_dir, "elin_harrow_portrait.png"), "png")

    assert Visuals.portrait_url("tin_valley", "elin_harrow", images_dir: dir) ==
             "/images/characters/tin_valley/elin_harrow_portrait.png"

    File.write!(Path.join(char_dir, "elin_harrow_portrait.webp"), "webp")

    assert Visuals.portrait_url("tin_valley", "elin_harrow", images_dir: dir) ==
             "/images/characters/tin_valley/elin_harrow_portrait.webp"
  end

  @tag :tmp_dir
  test "rejects nil, empty, and path-traversal inputs", %{tmp_dir: dir} do
    assert Visuals.place_image_url(nil, "valley_inn", images_dir: dir) == nil
    assert Visuals.place_image_url("tin_valley", nil, images_dir: dir) == nil
    assert Visuals.place_image_url("", "valley_inn", images_dir: dir) == nil
    assert Visuals.place_image_url("../etc", "passwd", images_dir: dir) == nil
    assert Visuals.portrait_url("tin_valley", "../elin", images_dir: dir) == nil
  end
end
