defmodule Mix.Tasks.VisualsTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.Visuals.{Character, Scene}

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  defp info do
    assert_received {:mix_shell, :info, [text]}
    text
  end

  test "visuals.character --dry-run prints the prompt of a complete adventure character" do
    Character.run(["Elin Harrow", "--dry-run"])
    text = info()
    assert text =~ "Elin Harrow, a human recruiter"
    assert text =~ "Out: priv/static/images/characters/tin_valley/elin_harrow_sheet.png"
  end

  test "visuals.character stops with an alert that names the missing fields" do
    error =
      assert_raise Mix.Error, fn ->
        Character.run(["elara_voss", "--adventure", "tin_valley", "--dry-run"])
      end

    assert error.message =~ "Elara Voss (priv/adventures/tin_valley/characters/elara_voss.json)"
    assert error.message =~ "appearance, role, demeanor/mood"
  end

  test "visuals.character stops on an unknown name" do
    assert_raise Mix.Error, ~r/no adventure character/, fn ->
      Character.run(["Nobody Here", "--dry-run"])
    end
  end

  @tag :tmp_dir
  test "visuals.scene --dry-run uses an existing sheet", %{tmp_dir: dir} do
    sheet = Path.join([dir, "tin_valley", "elin_harrow_sheet.png"])
    File.mkdir_p!(Path.dirname(sheet))
    File.write!(sheet, "png")

    Scene.run(
      ~w(--prompt door --out tmp/door.png --character elin_harrow --sheets-dir #{dir} --dry-run)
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
end
