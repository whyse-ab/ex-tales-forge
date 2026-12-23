defmodule Mix.Tasks.Ci do
  @moduledoc """
  Runs the checks of the CI `Test` and `Dialyzer` jobs locally. Run it once,
  right before opening the PR, and do not open the PR until it is green.

      mix ci          # every check, once before opening the PR
      mix ci --fast   # no dialyzer, docs or docs.check_links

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

  @shortdoc "Runs the CI Test and Dialyzer checks locally"

  # The mix commands of the Test and Dialyzer jobs in .github/workflows/ci.yml,
  # in the same order.
  @checks [
    "deps.unlock --check-unused",
    "compile --warnings-as-errors",
    "format --check-formatted",
    "deploy.check_boundaries",
    "areas.check --base <base>",
    "credo --strict",
    "health.check --base <base>",
    "test --warnings-as-errors --slowest-modules 10",
    "docs --warnings-as-errors",
    "docs.check_links doc",
    "hex.audit",
    "dialyzer"
  ]

  # The slow checks that `--fast` skips.
  @slow ["docs --warnings-as-errors", "docs.check_links doc", "dialyzer"]

  @doc "The checks, in run order. `<base>` is the merge base with main."
  @spec checks() :: [String.t()]
  def checks, do: @checks

  @impl Mix.Task
  def run(args) do
    {opts, _} = OptionParser.parse!(args, strict: [fast: :boolean])
    base = merge_base()

    @checks
    |> Enum.reject(&(opts[:fast] && &1 in @slow))
    |> run_all(&mix(&1, base))
  end

  @doc """
  Runs every check with `runner`, which returns the exit status. Prints one
  summary line for each check, then raises if a check failed.
  """
  @spec run_all([String.t()], (String.t() -> non_neg_integer())) :: :ok
  def run_all(checks, runner) do
    results = Enum.map(checks, &{&1, runner.(&1)})
    Mix.shell().info("\nmix ci summary:")
    Enum.each(results, fn {check, status} -> Mix.shell().info(line(check, status)) end)

    case Enum.count(results, fn {_, status} -> status != 0 end) do
      0 -> Mix.shell().info("mix ci: all #{length(results)} checks passed")
      failed -> Mix.raise("mix ci: #{failed} of #{length(results)} checks failed")
    end
  end

  defp line(check, 0), do: "ok      mix #{check}"
  defp line(check, _), do: "failed  mix #{check}"

  defp mix(check, base) do
    command = "mix " <> String.replace(check, "<base>", base)
    Mix.shell().info("\n==> #{command}")
    Mix.shell().cmd(command, env: [{"MIX_ENV", "test"}])
  end

  defp merge_base do
    git!(~w(fetch --quiet origin main))
    git!(~w(merge-base HEAD origin/main)) |> String.trim()
  end

  defp git!(args) do
    case System.cmd("git", args, stderr_to_stdout: true) do
      {out, 0} -> out
      {out, _} -> Mix.raise("git #{Enum.join(args, " ")} failed: #{out}")
    end
  end
end
