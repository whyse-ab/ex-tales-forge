defmodule TalesForge.World.SceneLinksTest do
  @moduledoc """
  Issue #1001: every `[[link]]` in a scene file names an entity of the Tin
  Valley pack (`TalesForge.SceneLinks`). `mix test` runs this check, so CI
  and `mix ci` run it too.
  """
  use ExUnit.Case, async: true

  alias TalesForge.SceneLinks

  @moduletag :tmp_dir

  setup_all do
    %{names: SceneLinks.names("tin_valley")}
  end

  test "every link in the real scene files resolves", %{names: names} do
    files = SceneLinks.scene_files()
    assert "docs/adventures/swords-of-tin-valley/scenes/01-marits-terms.md" in files
    assert Enum.flat_map(files, &SceneLinks.broken(&1, names)) == []
  end

  test "a link resolves by name and by alias, and a link in backticks is skipped",
       %{names: names, tmp_dir: dir} do
    path = Path.join(dir, "scene.md")
    File.write!(path, "Setup: [[Brenna Holt]] in [[common room]].\nSyntax: `[[name]]`.\n")

    assert SceneLinks.broken(path, names) == []
  end

  test "a link to a missing entity fails with the file, the line and the link",
       %{names: names, tmp_dir: dir} do
    path = Path.join(dir, "scene.md")
    File.write!(path, "# Scene\n\nSetup: [[Valley Inn]] and [[Nobody Atall]].\n")

    assert SceneLinks.broken(path, names) == ["#{path}:3: [[Nobody Atall]]"]
  end
end
