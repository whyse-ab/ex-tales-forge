defmodule Mix.Tasks.VisualsTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.Visuals.{Character, Place, Portrait, Scene}

  @png <<0x89, "PNG", 13, 10, 26, 10, "png-data">>
  @jpeg <<0xFF, 0xD8, 0xFF, 0xE0, "jpeg-data">>
  @webp <<"RIFF", 0, 0, 0, 0, "WEBP", "webp-data">>

  setup do
    Mix.shell(Mix.Shell.Process)
    prev_key = System.get_env("XAI_API_KEY")
    System.put_env("XAI_API_KEY", "test-key")

    on_exit(fn ->
      Mix.shell(Mix.Shell.IO)

      if prev_key,
        do: System.put_env("XAI_API_KEY", prev_key),
        else: System.delete_env("XAI_API_KEY")
    end)
  end

  defp info do
    assert_received {:mix_shell, :info, [text]}
    text
  end

  defp error_output do
    assert_received {:mix_shell, :error, [text]}
    text
  end

  defp stub_image(bytes) do
    Req.Test.stub(TalesForge.AI.Image.XAI, fn conn ->
      Req.Test.json(conn, %{"data" => [%{"b64_json" => Base.encode64(bytes)}]})
    end)
  end

  test "visuals.character --dry-run prints the prompt of a complete adventure character" do
    Character.run(["Elin Harrow", "--dry-run"])
    text = info()
    assert text =~ "Elin Harrow, a human recruiter"
    assert text =~ "Out: priv/static/images/characters/tin_valley/elin_harrow_sheet.<ext>"
  end

  @tag :tmp_dir
  test "visuals.character stops with an alert that names the missing fields", %{tmp_dir: dir} do
    fixture = "visuals_incomplete_fixture"
    root = Path.join(:code.priv_dir(:ex_tales_forge), "adventures")
    File.cp_r!("test/fixtures/visuals/incomplete_character", dir)
    File.cp_r!(dir, Path.join(root, fixture))
    for sub <- ~w(fronts npcs), do: File.mkdir_p!(Path.join([root, fixture, sub]))
    on_exit(fn -> File.rm_rf!(Path.join(root, fixture)) end)

    error =
      assert_raise Mix.Error, fn ->
        Character.run(["incomplete_hero", "--adventure", fixture, "--dry-run"])
      end

    assert error.message =~
             "Incomplete Hero (priv/adventures/visuals_incomplete_fixture/characters/incomplete_hero.json)"

    assert error.message =~ "appearance, role, demeanor/mood"
  end

  test "visuals.character stops on an unknown name" do
    assert_raise Mix.Error, ~r/no adventure character/, fn ->
      Character.run(["Nobody Here", "--dry-run"])
    end
  end

  @tag :tmp_dir
  test "visuals.character defaults output extension to match returned MIME type", %{tmp_dir: dir} do
    for {bytes, ext, mime} <- [
          {@jpeg, ".jpg", "image/jpeg"},
          {@png, ".png", "image/png"},
          {@webp, ".webp", "image/webp"}
        ] do
      stub_image(bytes)
      Character.run(["elin_harrow", "--adventure", "tin_valley", "--sheets-dir", dir])
      expected = Path.join([dir, "tin_valley", "elin_harrow_sheet" <> ext])
      assert File.read!(expected) == bytes
      assert info() =~ "Wrote #{expected} (#{mime}"
      refute_received {:mix_shell, :error, _}
    end
  end

  @tag :tmp_dir
  test "visuals.character warns when explicit --out extension does not match MIME type", %{
    tmp_dir: dir
  } do
    stub_image(@jpeg)
    out = Path.join(dir, "elin.png")
    Character.run(["elin_harrow", "--adventure", "tin_valley", "--out", out])

    assert File.read!(out) == @jpeg
    warning = error_output()
    assert warning =~ "Warning:"
    assert warning =~ ".png"
    assert warning =~ "image/jpeg"
    assert warning =~ ".jpg"
    assert info() =~ "Wrote #{out} (image/jpeg"
  end

  @tag :tmp_dir
  test "visuals.scene --dry-run uses an existing sheet", %{tmp_dir: dir} do
    sheet = Path.join([dir, "tin_valley", "elin_harrow_sheet.jpg"])
    File.mkdir_p!(Path.dirname(sheet))
    File.write!(sheet, @jpeg)

    Scene.run(
      ~w(--prompt door --out tmp/door.jpg --character elin_harrow --sheets-dir #{dir} --dry-run)
    )

    assert info() =~ "References: #{sheet}"
  end

  @tag :tmp_dir
  test "visuals.scene stops with the command that makes a missing sheet", %{tmp_dir: dir} do
    error =
      assert_raise Mix.Error, fn ->
        Scene.run(
          ~w(--prompt door --out tmp/door.png --character elin_harrow --sheets-dir #{dir} --dry-run)
        )
      end

    assert error.message =~ "Run: mix visuals.character elin_harrow --adventure tin_valley"
  end

  @tag :tmp_dir
  test "visuals.scene defaults output extension to match returned MIME type", %{tmp_dir: dir} do
    for {bytes, ext, mime} <- [{@jpeg, ".jpg", "image/jpeg"}, {@png, ".png", "image/png"}] do
      stub_image(bytes)
      Scene.run(~w(--prompt door --scenes-dir #{dir}))
      expected = Path.join(dir, "scene" <> ext)
      assert File.read!(expected) == bytes
      assert info() =~ "Wrote #{expected} (#{mime}"
      refute_received {:mix_shell, :error, _}
    end
  end

  @tag :tmp_dir
  test "visuals.scene warns when explicit --out extension does not match MIME type", %{
    tmp_dir: dir
  } do
    stub_image(@jpeg)
    out = Path.join(dir, "door.png")
    Scene.run(~w(--prompt door --out #{out}))

    assert File.read!(out) == @jpeg
    warning = error_output()
    assert warning =~ "Warning:"
    assert warning =~ ".png"
    assert warning =~ "image/jpeg"
    assert warning =~ ".jpg"
    assert info() =~ "Wrote #{out} (image/jpeg"
  end

  test "visuals.scene --dry-run prints the guarded scene prompt" do
    Scene.run(~w(--prompt door --dry-run))
    text = info()

    assert text =~
             "Prompt:\ndoor Grounded adult heroic fantasy, realistic oil-and-ink book-plate illustration"

    assert text =~ "Pre-industrial medieval-fantasy setting and attire"
  end

  @tag :tmp_dir
  test "visuals.scene sends the guarded scene prompt to the adapter", %{tmp_dir: dir} do
    test_pid = self()

    Req.Test.stub(TalesForge.AI.Image.XAI, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:request_body, body})
      Req.Test.json(conn, %{"data" => [%{"b64_json" => Base.encode64(@jpeg)}]})
    end)

    Scene.run(~w(--prompt door --scenes-dir #{dir}))
    assert_received {:request_body, body}

    assert body =~
             "door Grounded adult heroic fantasy, realistic oil-and-ink book-plate illustration"

    assert body =~ "Pre-industrial medieval-fantasy setting and attire"
    assert body =~ "strictly no modern clothing"
  end

  @tag :tmp_dir
  test "visuals.place builds the prompt from the place and its grid and writes the image",
       %{tmp_dir: dir} do
    me = self()

    Req.Test.stub(TalesForge.AI.Image.XAI, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(me, {:prompt, Jason.decode!(body)["prompt"]})
      Req.Test.json(conn, %{"data" => [%{"b64_json" => Base.encode64(@png)}]})
    end)

    Place.run(~w(tin_valley valley_inn --places-dir #{dir}))

    assert_received {:prompt, prompt}
    assert prompt =~ "looking in from the main door on the north wall"
    assert prompt =~ "20 m wide"
    out = Path.join([dir, "tin_valley", "valley_inn.png"])
    assert File.read!(out) == @png
    assert info() =~ "Wrote #{out}"
  end

  test "visuals.place documents served priv/static/images/places default path" do
    {:docs_v1, _, _, _, %{"en" => doc}, _, _} = Code.fetch_docs(Place)
    assert doc =~ "priv/static/images/places/<adventure>/<place_id>.<ext>"
  end

  test "visuals.place stops on a place with no appearance" do
    assert_raise Mix.Error, ~r/tin_valley_village has no appearance/, fn ->
      Place.run(~w(tin_valley tin_valley_village))
    end
  end

  defp make_fixture_sheet!(path) do
    File.mkdir_p!(Path.dirname(path))

    cond do
      magick = System.find_executable("magick") ->
        {_, 0} = System.cmd(magick, ["-size", "600x336", "xc:gray", path])

      ffmpeg = System.find_executable("ffmpeg") ->
        {_, 0} =
          System.cmd(ffmpeg, [
            "-y",
            "-loglevel",
            "error",
            "-f",
            "lavfi",
            "-i",
            "color=c=gray:s=600x336:d=1",
            "-frames:v",
            "1",
            path
          ])

      true ->
        flunk("neither magick nor ffmpeg is installed for fixture generation")
    end
  end

  @tag :image_tool
  @tag :tmp_dir
  test "visuals.portrait crops a turnaround sheet into a square WebP", %{tmp_dir: dir} do
    sheet = Path.join([dir, "tin_valley", "elin_harrow_sheet.png"])
    make_fixture_sheet!(sheet)

    Portrait.run([
      "elin_harrow",
      "--adventure",
      "tin_valley",
      "--sheets-dir",
      dir,
      "--size",
      "128"
    ])

    out = Path.join([dir, "tin_valley", "elin_harrow_portrait.webp"])
    assert File.regular?(out)
    assert <<"RIFF", _::binary-size(4), "WEBP", _::binary>> = File.read!(out)
    assert info() =~ "Wrote #{out} (128x128 webp"

    if magick = System.find_executable("magick") do
      {dims, 0} = System.cmd(magick, ["identify", "-format", "%wx%h", out])
      assert String.trim(dims) == "128x128"
    end
  end

  @tag :image_tool
  @tag :tmp_dir
  test "visuals.portrait --all crops every sheet in an adventure", %{tmp_dir: dir} do
    make_fixture_sheet!(Path.join([dir, "tin_valley", "elin_harrow_sheet.png"]))
    make_fixture_sheet!(Path.join([dir, "tin_valley", "innkeep_sheet.jpg"]))

    Portrait.run([
      "--all",
      "--adventure",
      "tin_valley",
      "--sheets-dir",
      dir,
      "--size",
      "96"
    ])

    assert File.regular?(Path.join([dir, "tin_valley", "elin_harrow_portrait.webp"]))
    assert File.regular?(Path.join([dir, "tin_valley", "innkeep_portrait.webp"]))
  end

  @tag :image_tool
  @tag :tmp_dir
  test "visuals.portrait raises a clear alert when the sheet is missing", %{tmp_dir: dir} do
    error =
      assert_raise Mix.Error, fn ->
        Portrait.run(["elin_harrow", "--adventure", "tin_valley", "--sheets-dir", dir])
      end

    assert error.message =~ "no turnaround sheet for elin_harrow"
    assert error.message =~ "mix visuals.character elin_harrow --adventure tin_valley"
  end

  @tag :tmp_dir
  test "visuals.portrait raises a clear alert when no local image tool is available", %{
    tmp_dir: dir
  } do
    error =
      assert_raise Mix.Error, fn ->
        Portrait.run([
          "elin_harrow",
          "--adventure",
          "tin_valley",
          "--sheets-dir",
          dir,
          "--tool",
          "none"
        ])
      end

    assert error.message =~ "no local image tool found"
  end

  @tag :tmp_dir
  test "visuals.portrait crops with ffmpeg when selected", %{tmp_dir: dir} do
    if System.find_executable("ffmpeg") do
      sheet = Path.join([dir, "tin_valley", "elin_harrow_sheet.png"])
      make_fixture_sheet!(sheet)

      Portrait.run([
        "elin_harrow",
        "--adventure",
        "tin_valley",
        "--sheets-dir",
        dir,
        "--size",
        "96",
        "--tool",
        "ffmpeg"
      ])

      out = Path.join([dir, "tin_valley", "elin_harrow_portrait.webp"])
      assert File.regular?(out)
      assert <<"RIFF", _::binary-size(4), "WEBP", _::binary>> = File.read!(out)
    end
  end
end
