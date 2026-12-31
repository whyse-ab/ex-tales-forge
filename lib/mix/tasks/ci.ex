defmodule Mix.Tasks.Ci do
  @moduledoc """
  Runs the checks of the CI `Test` and `Dialyzer` jobs locally.

      mix ci --fast --changed   # default before a PR: fast checks, then affected tests
      mix ci --fast             # the fast static checks
      mix ci                    # every check: the full local mirror of CI

  `mix ci --fast` runs the fast static checks and skips `test`, `docs`,
  `docs.check_links` and `dialyzer`. `--changed` then runs the affected tests
  when these checks pass. GitHub CI runs the full suite on the PR.

  The task runs every check, also when one fails. Then it prints one summary
  line for each check and exits non-zero if a check failed. `<base>` is
  `git merge-base HEAD origin/main` after `git fetch origin main`, the base
  that CI measures a PR against. Every check runs with `MIX_ENV=test`, as in
  CI.

  `mix ci` mirrors CI. It does not replace CI. The drift test
  (`test/mix/tasks/ci_test.exs`) keeps the list of checks in step with
  `.github/workflows/ci.yml`.
  """

  use Mix.Task

  alias Mix.Tasks.Ci.Changes

  @shortdoc "Runs the CI Test and Dialyzer checks locally"

  @checks [
    "deps.unlock --check-unused",
    "compile --warnings-as-errors",
    "format --check-formatted",
    "deploy.check_boundaries",
    "areas.check --base <base>",
    "credo --strict",
    "health.check --base <base>",
    "test --warnings-as-errors",
    "docs --warnings-as-errors",
    "docs.check_links doc",
    "hex.audit",
    "dialyzer"
  ]

  @slow [
    "test --warnings-as-errors",
    "docs --warnings-as-errors",
    "docs.check_links doc",
    "dialyzer"
  ]

  @doc false
  @spec checks(keyword()) :: [String.t()]
  def checks(opts \\ [])
  def checks(fast: true), do: @checks -- @slow
  def checks(_opts), do: @checks

  @impl Mix.Task
  def run(args) do
    {changed, check_opts} = Changes.parse!(args)
    base = Changes.merge_base()
    runner = &Changes.mix(&1, base)

    check_opts
    |> checks()
    |> run_all(runner)

    if changed, do: run_affected(base, runner), else: :ok
  end

  defp run_affected(base, runner) do
    case Changes.affected_tests(base) do
      [] ->
        Mix.shell().info("no affected tests")
        :ok

      files ->
        run_all([Enum.join(["test --warnings-as-errors" | files], " ")], runner)
    end
  end

  @doc """
  Runs every check with `runner`, which returns the exit status. Prints one
  summary line for each check, then raises if a check failed.
  """
  @spec run_all([String.t()], (String.t() -> non_neg_integer())) :: :ok
  def run_all(checks, runner) do
    results = Enum.map(checks, &{&1, runner.(&1)})
    Mix.shell().info("\nmix ci summary:")
    Enum.each(results, &Mix.shell().info(line(&1)))

    case Enum.reject(results, &match?({_, 0}, &1)) do
      [] -> Mix.shell().info("mix ci: all #{length(results)} checks passed")
      failed -> Mix.raise("mix ci: #{length(failed)} of #{length(results)} checks failed")
    end
  end

  defp line({check, 0}), do: "ok      mix #{check}"
  defp line({check, _}), do: "failed  mix #{check}"
end
