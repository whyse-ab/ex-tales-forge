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
    assert Visuals.prologue_plate_url("tin_valley", "../drovers_rest", images_dir: dir) == nil
    assert Visuals.prologue_plate_url(nil, "drovers_rest", images_dir: dir) == nil
  end

  @tag :tmp_dir
  test "prologue_plate_url returns served URL with extension precedence and nil when absent", %{
    tmp_dir: dir
  } do
    assert Visuals.prologue_plate_url("tin_valley", "drovers_rest", images_dir: dir) == nil

    plate_dir = Path.join([dir, "prologue", "tin_valley"])
    File.mkdir_p!(plate_dir)

    File.write!(Path.join(plate_dir, "drovers_rest.png"), "png")

    assert Visuals.prologue_plate_url("tin_valley", "drovers_rest", images_dir: dir) ==
             "/images/prologue/tin_valley/drovers_rest.png"

    File.write!(Path.join(plate_dir, "drovers_rest.jpeg"), "jpeg")

    assert Visuals.prologue_plate_url("tin_valley", "drovers_rest", images_dir: dir) ==
             "/images/prologue/tin_valley/drovers_rest.jpeg"

    File.write!(Path.join(plate_dir, "drovers_rest.jpg"), "jpg")

    assert Visuals.prologue_plate_url("tin_valley", "drovers_rest", images_dir: dir) ==
             "/images/prologue/tin_valley/drovers_rest.jpg"

    File.write!(Path.join(plate_dir, "drovers_rest.webp"), "webp")

    assert Visuals.prologue_plate_url("tin_valley", "drovers_rest", images_dir: dir) ==
             "/images/prologue/tin_valley/drovers_rest.webp"
  end

  describe "Tin Valley shipped visuals" do
    @npc_dir Path.join(:code.priv_dir(:ex_tales_forge), "adventures/tin_valley/npcs")
    @npc_ids @npc_dir
             |> File.ls!()
             |> Enum.filter(&String.ends_with?(&1, ".json"))
             |> Enum.map(&Path.rootname/1)
             |> Enum.sort()

    test "all 12 Tin Valley characters resolve a portrait_url and the file exists" do
      assert length(@npc_ids) == 12

      for id <- @npc_ids do
        url = Visuals.portrait_url("tin_valley", id)
        assert url == "/images/characters/tin_valley/#{id}_portrait.webp"

        file =
          Path.join(
            Application.app_dir(:ex_tales_forge, "priv/static"),
            String.trim_leading(url, "/")
          )

        assert File.regular?(file), "Expected portrait file to exist: #{file}"
      end
    end

    test "valley_inn resolves its place_image_url and the file exists" do
      url = Visuals.place_image_url("tin_valley", "valley_inn")
      assert url == "/images/places/tin_valley/valley_inn.webp"

      file =
        Path.join(
          Application.app_dir(:ex_tales_forge, "priv/static"),
          String.trim_leading(url, "/")
        )

      assert File.regular?(file), "Expected place image file to exist: #{file}"
    end

    test "Tin Valley prologue plates resolve and all three WebP files exist" do
      for slug <- ~w(drovers_rest the_narrows valley_inn_doorway) do
        url = Visuals.prologue_plate_url("tin_valley", slug)
        assert url == "/images/prologue/tin_valley/#{slug}.webp"

        file =
          Path.join(
            Application.app_dir(:ex_tales_forge, "priv/static"),
            String.trim_leading(url, "/")
          )

        assert File.regular?(file), "Expected prologue plate file to exist: #{file}"
      end
    end
  end
end
