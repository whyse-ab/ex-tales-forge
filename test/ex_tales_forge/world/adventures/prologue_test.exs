defmodule TalesForge.World.Adventures.PrologueTest do
  # Writes throwaway packs into priv/adventures, so not async.
  use ExUnit.Case, async: false

  alias TalesForge.World.Adventures
  alias TalesForge.World.Adventures.Prologue
  alias TalesForge.World.Pack.Frontmatter

  # A throwaway adventure whose prologue.md is `content`.
  defp install(content) do
    id = "zz_test_prologue_#{System.unique_integer([:positive])}"
    dir = Path.join([:code.priv_dir(:ex_tales_forge), "adventures", id])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "prologue.md"), content)
    on_exit(fn -> File.rm_rf!(dir) end)
    id
  end

  test "a player_safe prologue is returned with its title and trimmed body" do
    id = install("---\nplayer_safe: true\ntitle: The Pass\n---\n\nFirst.\n\nSecond.\n")

    assert {:ok,
            %Prologue{adventure_id: ^id, title: "The Pass", body: "First.\n\nSecond.", plates: []}} =
             Prologue.fetch(id)
  end

  @tag :tmp_dir
  test "plates frontmatter resolves existing files in beat order and drops missing files", %{
    tmp_dir: dir
  } do
    id =
      install("""
      ---
      player_safe: true
      title: The Pass
      plates:
        - 6: second_plate
        - 1: first_plate
        - 9: missing_plate
        - 0: zero_beat
        - bad_line
      ---

      First.
      """)

    plate_dir = Path.join([dir, "prologue", id])
    File.mkdir_p!(plate_dir)
    File.write!(Path.join(plate_dir, "first_plate.webp"), "webp")
    File.write!(Path.join(plate_dir, "second_plate.jpg"), "jpg")

    prev = Application.get_env(:ex_tales_forge, :visuals_images_dir)
    Application.put_env(:ex_tales_forge, :visuals_images_dir, dir)

    on_exit(fn ->
      if prev,
        do: Application.put_env(:ex_tales_forge, :visuals_images_dir, prev),
        else: Application.delete_env(:ex_tales_forge, :visuals_images_dir)
    end)

    assert {:ok, %Prologue{plates: plates}} = Prologue.fetch(id)

    assert plates == [
             %{beat: 1, slug: "first_plate", url: "/images/prologue/#{id}/first_plate.webp"},
             %{beat: 6, slug: "second_plate", url: "/images/prologue/#{id}/second_plate.jpg"}
           ]
  end

  test "anything but the boolean true is not shown" do
    unsafe = [
      "---\nplayer_safe: false\ntitle: T\n---\n\nText.\n",
      "---\nplayer_safe: \"true\"\ntitle: T\n---\n\nText.\n",
      "---\nplayer_safe: yes\ntitle: T\n---\n\nText.\n",
      "---\ntitle: T\n---\n\nText.\n",
      "---\nplayer_safe: true\n---\n\nText.\n",
      "---\nplayer_safe: true\ntitle: T\n---\n\n\n",
      "player_safe: true\ntitle: T\n\nText.\n",
      ""
    ]

    for content <- unsafe do
      assert Prologue.fetch(install(content)) == :none, inspect(content)
    end
  end

  test "no file, an unknown pack and a bad id give :none, never an error" do
    assert Prologue.fetch("generic-demo") == :none
    assert Prologue.fetch("zz_no_such_pack") == :none
    assert Prologue.fetch("../tin_valley") == :none
    assert Prologue.fetch(nil) == :none
  end

  describe "shipped prologues" do
    test "each listed adventure is player_safe and fetch/1 returns it" do
      for %Adventures{id: id} <- Adventures.list() do
        path = Path.join(Adventures.dir(id), "prologue.md")
        assert {%{"player_safe" => true, "title" => title}, body} = Frontmatter.read!(path)
        assert title != "" and body != ""

        assert {:ok, %Prologue{adventure_id: ^id, title: ^title, body: fetched}} =
                 Prologue.fetch(id)

        assert fetched == String.trim(body)
      end
    end

    test "the shipped titles and opening lines are the reviewed texts" do
      assert {:ok, %Prologue{title: "Swords of Tin Valley", body: body}} =
               Prologue.fetch("tin_valley")

      assert body =~ "You were the last one Elin Harrow hired."
      assert body =~ "Four days on the pass road taught you who you were riding with."
      assert body =~ "her mother, **Marit Harrow**."
      refute body =~ "reckoning"

      assert {:ok, %Prologue{title: "Crossroads Hamlet", body: body}} =
               Prologue.fetch("crossroads_ledger")

      assert body =~ "This is a tale of a roadside hamlet"
      assert body =~ "You are inside, at the start of the road."
    end

    test "Tin Valley resolves all three shipped WebP prologue plates and Crossroads has none" do
      assert {:ok, %Prologue{plates: plates}} = Prologue.fetch("tin_valley")

      assert plates == [
               %{
                 beat: 1,
                 slug: "drovers_rest",
                 url: "/images/prologue/tin_valley/drovers_rest.webp"
               },
               %{
                 beat: 6,
                 slug: "the_narrows",
                 url: "/images/prologue/tin_valley/the_narrows.webp"
               },
               %{
                 beat: 9,
                 slug: "valley_inn_doorway",
                 url: "/images/prologue/tin_valley/valley_inn_doorway.webp"
               }
             ]

      assert {:ok, %Prologue{plates: []}} = Prologue.fetch("crossroads_ledger")
    end

    test "the files carry no reviewer field; git history records the review" do
      allowed = ["plates", "player_safe", "title"]

      for %Adventures{id: id} <- Adventures.list() do
        {fm, _body} = id |> Adventures.dir() |> Path.join("prologue.md") |> Frontmatter.read!()
        assert Map.has_key?(fm, "player_safe")
        assert Map.has_key?(fm, "title")
        assert Map.keys(fm) -- allowed == []
      end
    end
  end
end
