defmodule TalesForge.Ops.Deploy.Lanes.NormalTest do
  use ExUnit.Case, async: true

  alias TalesForge.Ops.Deploy.Lanes.Normal

  doctest Normal

  @dir Path.expand("../../../fixtures/security_lane", __DIR__)

  defp fixture(name), do: File.read!(Path.join(@dir, name))

  defp input(overrides \\ []) do
    Map.merge(
      %{
        files: ["lib/ex_tales_forge/game/rules.ex"],
        old_lock: fixture("base.lock"),
        new_lock: fixture("base.lock"),
        old_mix_exs: fixture("mix_base.exs"),
        new_mix_exs: fixture("mix_base.exs")
      },
      Map.new(overrides)
    )
  end

  describe "check/1 ships" do
    test "a game change with the dependencies untouched" do
      assert %{ship: true, reasons: []} = Normal.check(input())
    end

    test "a minor and a major bump of existing hex packages, with a version pin" do
      for lock <- ["minor.lock", "major.lock"] do
        result =
          Normal.check(
            input(
              files: ["lib/a.ex", "mix.exs", "mix.lock"],
              new_lock: fixture(lock),
              new_mix_exs: fixture("mix_pin.exs")
            )
          )

        assert result.ship, inspect(result.reasons)
      end
    end
  end

  describe "check/1 waits for a founder" do
    test "nothing but docs, tests and Markdown changed" do
      result =
        Normal.check(input(files: ["docs/health/history.csv", "test/a_test.exs", "AGENTS.md"]))

      refute result.ship
      assert [reason] = result.reasons
      assert reason =~ "nothing to deploy"
    end

    test "a package added in the lock" do
      result = Normal.check(input(new_lock: fixture("added.lock")))
      refute result.ship
      assert Enum.join(result.reasons) =~ "added"
    end

    test "a git ref in the lock" do
      result = Normal.check(input(new_lock: fixture("git.lock")))
      refute result.ship
      assert Enum.join(result.reasons) =~ "Package guard"
    end

    test "a package removed from the lock" do
      result =
        Normal.check(input(old_lock: fixture("added.lock"), new_lock: fixture("base.lock")))

      refute result.ship
      assert Enum.join(result.reasons) =~ "removed"
    end

    test "a dep added in mix.exs" do
      result = Normal.check(input(new_mix_exs: fixture("mix_new_dep.exs")))
      refute result.ship
      assert Enum.join(result.reasons) =~ "jason"
    end

    test "a git dep added in mix.exs" do
      git_exs =
        String.replace(
          fixture("mix_base.exs"),
          ~s({:plug, "~> 1.18"}),
          ~s({:plug, "~> 1.18", git: "https://example.com/plug.git"})
        )

      result = Normal.check(input(new_mix_exs: git_exs))
      refute result.ship
      assert Enum.join(result.reasons) =~ "non-hex ref"
    end

    test "a lock that cannot be read, or is missing" do
      refute Normal.check(input(new_lock: "not a lock")).ship
      refute Normal.check(input(new_lock: nil)).ship
      refute Normal.check(input(new_mix_exs: nil)).ship
    end
  end
end

defmodule TalesForge.Ops.Deploy.Lanes.NormalMainTest do
  # Not async: main/1 reads the current directory and GITHUB_OUTPUT.
  use ExUnit.Case, async: false

  alias TalesForge.Ops.Deploy.Lanes.Normal

  @moduletag :tmp_dir
  @dir Path.expand("../../../fixtures/security_lane", __DIR__)

  defp fixture(name), do: File.read!(Path.join(@dir, name))

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], stderr_to_stdout: true)
    String.trim(out)
  end

  defp commit(dir, files, msg) do
    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end

    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", msg])
    git!(dir, ["rev-parse", "HEAD"])
  end

  defp run_main(dir, args) do
    out = Path.join(dir, "gh_output")
    File.rm(out)
    System.put_env("GITHUB_OUTPUT", out)
    File.cd!(dir, fn -> ExUnit.CaptureIO.capture_io(fn -> Normal.main(args) end) end)
    System.delete_env("GITHUB_OUTPUT")
    File.read!(out)
  end

  @tag capture_log: true
  test "ship=true for a code merge, ship=false for docs only, a new package or an unknown production",
       %{tmp_dir: dir} do
    git!(dir, ["init", "-q"])

    base =
      commit(
        dir,
        [
          {"mix.lock", fixture("base.lock")},
          {"mix.exs", fixture("mix_base.exs")},
          {"lib/a.ex", "a"}
        ],
        "base"
      )

    code = commit(dir, [{"lib/a.ex", "b"}], "code")
    docs = commit(dir, [{"docs/a.md", "x"}], "docs")

    pkg =
      commit(
        dir,
        [{"mix.lock", fixture("added.lock")}, {"mix.exs", fixture("mix_new_dep.exs")}],
        "package"
      )

    assert run_main(dir, ["--sha", code, "--production", base]) =~ "ship=true"
    assert run_main(dir, ["--sha", docs, "--production", code]) =~ "ship=false"
    assert run_main(dir, ["--sha", docs, "--production", base]) =~ "ship=true"
    assert run_main(dir, ["--sha", pkg, "--production", base]) =~ "ship=false"
    assert run_main(dir, ["--sha", code, "--production", ""]) =~ "ship=false"
    assert run_main(dir, ["--sha", base, "--production", code]) =~ "ship=false"
  end
end
