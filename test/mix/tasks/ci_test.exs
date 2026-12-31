defmodule Mix.Tasks.CiTest.Shell do
  defdelegate info(message), to: Mix.Shell.Process
  defdelegate error(message), to: Mix.Shell.Process
  defdelegate prompt(message), to: Mix.Shell.Process
  defdelegate yes?(message, options), to: Mix.Shell.Process

  def cmd(command, _opts) do
    send(self(), {:ran, command})
    failing = Process.get(:failing_command)

    if failing && String.starts_with?(command, failing), do: 1, else: 0
  end
end

defmodule Mix.Tasks.CiTest do
  # The tests set the global Mix shell, so they do not run async.
  use ExUnit.Case, async: false

  alias Mix.Tasks.Ci

  # CI-only commands: CI runs them, `mix ci` does not.
  # - deps.get: CI installs the deps; a local clone has them.
  # - dialyzer --plt: CI builds the PLT in its own step; `mix dialyzer` builds it when needed.
  @ci_only ["deps.get", "dialyzer --plt"]

  # CI-only flags, removed from a CI command before the compare.
  # - --cover: test coverage stays CI-only (`test --cover`).
  # - --format github: Dialyzer warnings as GitHub annotations on the PR.
  @ci_only_flags ["--cover", "--format github"]

  @fast_checks [
    "deps.unlock --check-unused",
    "compile --warnings-as-errors",
    "format --check-formatted",
    "deploy.check_boundaries",
    "areas.check --base <base>",
    "credo --strict",
    "health.check --base <base>",
    "hex.audit"
  ]

  @slow_checks [
    "test --warnings-as-errors",
    "docs --warnings-as-errors",
    "docs.check_links doc",
    "dialyzer"
  ]

  describe "drift" do
    test "every mix command of the CI Test and Dialyzer jobs is in mix ci" do
      ci_commands = ci_commands()

      assert ci_commands != []
      assert Enum.uniq(ci_commands) -- Ci.checks() == []
    end
  end

  describe "checks/1" do
    test "--fast runs all fast static checks and skips the slow checks" do
      assert Ci.checks(fast: true) == @fast_checks

      for check <- @slow_checks do
        refute check in Ci.checks(fast: true)
      end
    end

    test "without --fast it includes every check from the CI workflow in order" do
      assert Ci.checks() == Enum.uniq(ci_commands())
      assert Ci.checks(fast: false) == Ci.checks()
    end
  end

  describe "run_all/2" do
    setup do
      Mix.shell(Mix.Shell.Process)
      on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    end

    test "runs every check, prints them all and raises at the end when one fails" do
      runner = fn check ->
        send(self(), {:ran, check})
        if check == "credo --strict", do: 1, else: 0
      end

      checks = ["compile --warnings-as-errors", "credo --strict", "hex.audit"]

      assert_raise Mix.Error, "mix ci: 1 of 3 checks failed", fn ->
        Ci.run_all(checks, runner)
      end

      for check <- checks, do: assert_received({:ran, ^check})
      assert_received {:mix_shell, :info, ["ok      mix compile --warnings-as-errors"]}
      assert_received {:mix_shell, :info, ["failed  mix credo --strict"]}
      assert_received {:mix_shell, :info, ["ok      mix hex.audit"]}
    end

    test "passes when every check passes" do
      assert :ok = Ci.run_all(["hex.audit"], fn _ -> 0 end)
      assert_received {:mix_shell, :info, ["mix ci: all 1 checks passed"]}
    end
  end

  describe "--changed" do
    setup do
      Mix.shell(Mix.Tasks.CiTest.Shell)
      dir = Path.join(System.tmp_dir!(), "ci_changed_#{System.unique_integer([:positive])}")
      File.mkdir_p!(dir)

      on_exit(fn ->
        Mix.shell(Mix.Shell.IO)
        File.rm_rf!(dir)
      end)

      git!(dir, ["init", "--quiet", "--initial-branch=main"])

      for path <- [
            "lib/a.ex",
            "lib/no_test.ex",
            "test/a_test.exs",
            "test/other_test.exs",
            "test/deleted_test.exs",
            "docs/a.md"
          ] do
        write(dir, path, "base\n")
      end

      commit(dir)
      git!(dir, ["remote", "add", "origin", "."])
      git!(dir, ["checkout", "--quiet", "-b", "feature"])
      {:ok, dir: dir}
    end

    test "runs the fast checks, then the mirror test of a changed lib file", %{dir: dir} do
      change(dir, "lib/a.ex")

      assert :ok = File.cd!(dir, fn -> Ci.run(["--fast", "--changed"]) end)

      assert ran() ==
               Enum.map(@fast_checks, &expected_command(&1, dir)) ++
                 ["mix test --warnings-as-errors test/a_test.exs"]
    end

    test "runs each changed or mirrored test once and omits deleted tests", %{dir: dir} do
      write(dir, "lib/a.ex", "changed\n")
      write(dir, "test/a_test.exs", "changed\n")
      write(dir, "test/other_test.exs", "changed\n")
      git!(dir, ["rm", "--quiet", "test/deleted_test.exs"])
      commit(dir)
      write(dir, "test/new_test.exs", "new\n")

      assert :ok = File.cd!(dir, fn -> Ci.run(["--changed", "--fast"]) end)

      assert Enum.filter(ran(), &String.starts_with?(&1, "mix test")) == [
               "mix test --warnings-as-errors test/a_test.exs test/new_test.exs test/other_test.exs"
             ]
    end

    test "runs no tests when a fast check fails", %{dir: dir} do
      change(dir, "lib/a.ex")
      Process.put(:failing_command, "mix credo --strict")

      error =
        assert_raise Mix.Error, fn ->
          File.cd!(dir, fn -> Ci.run(["--fast", "--changed"]) end)
        end

      assert error.message == "mix ci: 1 of 8 checks failed"
      assert ran() == Enum.map(@fast_checks, &expected_command(&1, dir))
      assert_received {:mix_shell, :info, ["failed  mix credo --strict"]}
    end

    test "fails when an affected test fails", %{dir: dir} do
      change(dir, "lib/a.ex")
      Process.put(:failing_command, "mix test")

      assert_raise Mix.Error, "mix ci: 1 of 1 checks failed", fn ->
        File.cd!(dir, fn -> Ci.run(["--fast", "--changed"]) end)
      end
    end

    for path <- ["docs/a.md", "lib/no_test.ex"] do
      @tag changed_path: path
      test "runs no tests when only #{path} changes", %{dir: dir, changed_path: path} do
        change(dir, path)

        assert :ok = File.cd!(dir, fn -> Ci.run(["--fast", "--changed"]) end)

        assert ran() == Enum.map(@fast_checks, &expected_command(&1, dir))
        assert_received {:mix_shell, :info, ["no affected tests"]}
      end
    end

    test "refuses --changed without --fast", %{dir: dir} do
      for args <- [["--changed"], ["--changed", "--no-fast"]] do
        assert_raise Mix.Error,
                     "mix ci: use --changed together with --fast, for example mix ci --fast --changed. Full mix ci runs every test.",
                     fn -> File.cd!(dir, fn -> Ci.run(args) end) end
      end

      assert ran() == []
    end
  end

  defp expected_command(check, dir) do
    base = dir |> git!(["rev-parse", "main"]) |> String.trim()
    "mix " <> String.replace(check, "<base>", base)
  end

  defp ran do
    receive do
      {:ran, command} -> [command | ran()]
    after
      0 -> []
    end
  end

  defp change(dir, path) do
    write(dir, path, "changed\n")
    commit(dir)
  end

  defp write(dir, path, content) do
    full = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, content)
  end

  defp commit(dir) do
    git!(dir, ["add", "--all"])

    git!(dir, [
      "-c",
      "user.name=Test",
      "-c",
      "user.email=test@example.com",
      "commit",
      "--quiet",
      "--no-gpg-sign",
      "-m",
      "change"
    ])
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end

  defp ci_commands do
    jobs = YamlElixir.read_from_file!(".github/workflows/ci.yml")["jobs"]

    for job <- ["test", "dialyzer"],
        %{"run" => run} <- jobs[job]["steps"],
        [_, command] <- Regex.scan(~r/^\s*mix\s+(.+)$/m, run),
        command = normalize(command),
        command not in @ci_only,
        do: command
  end

  defp normalize(command) do
    @ci_only_flags
    |> Enum.reduce(command, &String.replace(&2, &1, ""))
    |> String.replace(~s("$base"), "<base>")
    |> String.split()
    |> Enum.join(" ")
  end
end
