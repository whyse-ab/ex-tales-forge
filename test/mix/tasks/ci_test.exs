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
