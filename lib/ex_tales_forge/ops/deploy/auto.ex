defmodule TalesForge.Ops.Deploy.Lanes.Auto do
  @moduledoc """
  The **auto** merge lane (`docs/design-auto-merge.md`): a pull request that
  CI can prove safe is merged by the bot with no founder review.

  A pull request takes the auto lane only when all of these are true:

    1. **No founder file.** No changed path is on the `[founder]` list in
       `.github/deploy-lanes.txt` (migrations and data under `priv/`, SQL,
       `mix.exs`/`mix.lock`, `fly*.toml`, `Dockerfile`, `rel/`, `config/`,
       `.github/`, `docs/decisions.md`).
    2. **No deletion** outside `docs/` and `test/`.
    3. **No `user-visible` label.** The label can only add founder review.
    4. **An auto class:** *docs-only* (every path under `docs/`) or
       *health-history* (head branch `health-history`, changing only
       `docs/health/history.csv` and `docs/health/trend.svg`). Refactors stay
       founder-approved until a Replay check runs in CI.
    5. **Every check on the head sha passed:** each check run and commit
       status is completed as success, skipped or neutral, and `Test` passed.

  Anything else is the normal lane: a founder approves and merges. The
  classification comes from the diff, never from the PR's title or the bot's
  word. Like `TalesForge.Ops.Deploy.Lanes`, this module uses only Elixir's standard
  library, so the workflow loads it from `main` with plain `elixir`.

      iex> lanes = TalesForge.Ops.Deploy.Lanes.parse("[admin]\\nlib/a.ex\\n[founder]\\nmix.lock\\n")
      iex> checks = [%{name: "Test", status: "completed", conclusion: "success"}]
      iex> input = %{files: [{"M", "docs/x.md"}], branch: "docs/x", labels: [], checks: checks}
      iex> TalesForge.Ops.Deploy.Lanes.Auto.check(lanes, input).lane
      :auto
      iex> TalesForge.Ops.Deploy.Lanes.Auto.check(lanes, %{input | files: [{"M", "mix.lock"}]}).lane
      :normal
  """

  alias TalesForge.Ops.Deploy.Lanes

  @health_branch "health-history"
  @health_files ["docs/health/history.csv", "docs/health/trend.svg"]
  @user_visible "user-visible"
  @passed ["success", "skipped", "neutral"]
  @may_delete ["docs/", "test/"]

  @typedoc "One changed file: its `git diff --name-status` letter and path."
  @type file :: {status :: String.t(), path :: String.t()}

  @typedoc "One check run or commit status on the head sha."
  @type check :: %{name: String.t(), status: String.t(), conclusion: String.t() | nil}

  @typedoc "What `check/2` needs about the pull request."
  @type input :: %{
          files: [file()],
          branch: String.t(),
          labels: [String.t()],
          checks: [check()]
        }

  @typedoc "The auto class of a pull request, or `nil` when it has none."
  @type class :: :docs_only | :health_history | nil

  @typedoc "The decision: the lane, the class and every rule with its result."
  @type result :: %{
          lane: :auto | :normal,
          class: class(),
          rules: [TalesForge.Ops.Deploy.Lanes.Security.rule()]
        }

  @doc "Decides the lane of a pull request from its diff, labels and checks."
  @spec check(Lanes.t(), input()) :: result()
  def check(lanes, input) do
    class = class(input)
    rules = path_rules(lanes, input) ++ [class_rule(class), checks_rule(input.checks)]
    lane = if Enum.all?(rules, & &1.ok), do: :auto, else: :normal
    %{lane: lane, class: if(lane == :auto, do: class), rules: rules}
  end

  @doc """
  The auto class the changed files and branch fit, before any other rule.

      iex> TalesForge.Ops.Deploy.Lanes.Auto.class(%{files: [{"M", "docs/health/trend.svg"}], branch: "health-history"})
      :health_history
      iex> TalesForge.Ops.Deploy.Lanes.Auto.class(%{files: [{"M", "docs/a.md"}, {"A", "lib/a.ex"}], branch: "x"})
      nil
  """
  @spec class(%{
          required(:files) => [file()],
          required(:branch) => String.t(),
          optional(atom()) => any()
        }) :: class()
  def class(%{files: []}), do: nil

  def class(%{files: files, branch: branch}) do
    paths = Enum.map(files, &elem(&1, 1))

    cond do
      branch == @health_branch and Enum.all?(paths, &(&1 in @health_files)) -> :health_history
      Enum.all?(paths, &String.starts_with?(&1, "docs/")) -> :docs_only
      true -> nil
    end
  end

  defp path_rules(lanes, %{files: files, labels: labels}) do
    founder = for {_status, path} <- files, Lanes.founder?(lanes, path), do: path

    deleted =
      for {"D", path} <- files,
          not Enum.any?(@may_delete, &String.starts_with?(path, &1)),
          do: path

    [
      rule("No founder file", "on `[founder]`", founder),
      rule("No deletion outside docs/ and test/", "deleted", deleted),
      label_rule(@user_visible in labels)
    ]
  end

  defp label_rule(true),
    do: %{name: "No `user-visible` label", ok: false, detail: "Labelled `user-visible`."}

  defp label_rule(false),
    do: %{name: "No `user-visible` label", ok: true, detail: "Not labelled `user-visible`."}

  defp rule(name, _what, []), do: %{name: name, ok: true, detail: "None."}

  defp rule(name, what, paths) do
    listed = paths |> Enum.take(10) |> Enum.map_join(", ", &"`#{&1}`")
    %{name: name, ok: false, detail: "#{length(paths)} #{what}: #{listed}"}
  end

  defp class_rule(:docs_only),
    do: %{name: "Auto class", ok: true, detail: "docs-only: every path is under `docs/`."}

  defp class_rule(:health_history),
    do: %{name: "Auto class", ok: true, detail: "health-history: only the two history files."}

  defp class_rule(nil),
    do: %{
      name: "Auto class",
      ok: false,
      detail: "Not docs-only or health-history (refactors wait for the Replay check)."
    }

  @doc """
  The checks rule: every check is completed as success, skipped or neutral,
  and `Test` is among them with success.

      iex> TalesForge.Ops.Deploy.Lanes.Auto.checks_rule([%{name: "Test", status: "completed", conclusion: "success"}]).ok
      true
      iex> TalesForge.Ops.Deploy.Lanes.Auto.checks_rule([%{name: "Test", status: "in_progress", conclusion: nil}]).ok
      false
  """
  @spec checks_rule([check()]) :: TalesForge.Ops.Deploy.Lanes.Security.rule()
  def checks_rule(checks) do
    failing = Enum.reject(checks, &passed?/1)
    test_ok = Enum.any?(checks, &(&1.name == "Test" and &1.conclusion == "success"))

    detail =
      cond do
        failing != [] ->
          "Not passed: " <> Enum.map_join(failing, ", ", &"`#{&1.name}` (#{describe(&1)})") <> "."

        not test_ok ->
          "No passed `Test` check on the head sha."

        true ->
          "All #{length(checks)} checks passed (success or skipped)."
      end

    %{name: "Every check on the head sha passed", ok: failing == [] and test_ok, detail: detail}
  end

  defp passed?(%{status: "completed", conclusion: conclusion}), do: conclusion in @passed
  defp passed?(_check), do: false

  defp describe(%{status: "completed", conclusion: conclusion}), do: conclusion || "none"
  defp describe(%{status: status}), do: status
end

defmodule TalesForge.Ops.Deploy.Lanes.AutoCLI do
  @moduledoc """
  Decides the auto merge lane (`TalesForge.Ops.Deploy.Lanes.Auto`) for
  `.github/workflows/security-lane.yml`, through `.github/scripts/auto_lane.exs`
  (plain `elixir`, run from `main`'s checkout so a PR cannot change its rules).

      # A pull request, after its CI run:
      elixir .github/scripts/auto_lane.exs pr --base <base sha> --head <head sha> \\
        --pr pr.json --checks checks.json

      # Dry run over merged pull requests (no merge, no GitHub call):
      elixir .github/scripts/auto_lane.exs history --prs prs.json

  `pr.json` is `gh pr view --json title,body,labels,headRefName`. `checks.json`
  is `{"checks": [{"name", "status", "conclusion"}]}`: the head sha's check runs
  and commit statuses (the workflow builds it with `gh api` and `jq`).
  `prs.json` is `{"prs": [...]}`, each a merged PR with `number`, `title`,
  `headRefName`, `labels`, `mergeCommit.oid` and its `checks`; its diff is the
  merge commit against its first parent.

  `pr` writes `lane=auto|normal` and `class=…` to `$GITHUB_OUTPUT` and the rules
  to `$GITHUB_STEP_SUMMARY`; `history` prints a Markdown table.
  """

  alias TalesForge.Ops.Deploy.Lanes
  alias TalesForge.Ops.Deploy.Lanes.Auto
  alias TalesForge.Ops.Deploy.Lanes.SecurityCLI
  alias TalesForge.Ops.Deploy.Lanes.Shell

  @deciding "What you're deciding:"

  @typedoc "Runs a git command (argument list) and returns `{output, exit_status}`."
  @type git :: ([String.t()] -> {String.t(), non_neg_integer()})

  @doc "Entry point for the script."
  @spec main([String.t()]) :: :ok
  def main([mode | argv]) when mode in ["pr", "history"] do
    {opts, _rest, _invalid} =
      OptionParser.parse(argv,
        strict: [
          base: :string,
          head: :string,
          pr: :string,
          checks: :string,
          prs: :string,
          lanes: :string
        ]
      )

    lanes = Lanes.load(opts[:lanes] || Lanes.default_path())
    run(mode, lanes, opts)
  end

  def main(_argv) do
    IO.puts(
      :stderr,
      "usage: auto_lane.exs pr|history [options] (see TalesForge.Ops.Deploy.Lanes.AutoCLI)"
    )

    System.halt(2)
  end

  defp run("pr", lanes, opts) do
    pr = read_json(opts[:pr])
    checks = read_json(opts[:checks])["checks"] || []
    {merge_base, 0} = Shell.git(["merge-base", opts[:base], opts[:head]])
    files = changed_files(&Shell.git/1, String.trim(merge_base), opts[:head])
    result = Auto.check(lanes, input(pr, files, checks))
    markdown = Enum.join(summary(result, pr), "\n") <> "\n"
    IO.puts(markdown)
    Shell.append_env("GITHUB_OUTPUT", "lane=#{result.lane}\nclass=#{result.class}\n")
    Shell.append_env("GITHUB_STEP_SUMMARY", markdown)
  end

  defp run("history", lanes, opts) do
    prs = read_json(opts[:prs])["prs"] || []
    IO.puts(history_table(lanes, prs, &Shell.git/1))
  end

  @doc "The input `Auto.check/2` needs, from `pr.json`, the changed files and the checks."
  @spec input(map(), [Auto.file()], [map()]) :: Auto.input()
  def input(pr, files, checks) do
    %{
      files: files,
      branch: pr["headRefName"] || "",
      labels: Enum.map(pr["labels"] || [], &(&1["name"] || "")),
      checks: Enum.map(checks, &check/1)
    }
  end

  defp check(map),
    do: %{name: map["name"] || "", status: map["status"] || "", conclusion: map["conclusion"]}

  @doc "The run summary: the verdict, every rule, and a note when a founder PR has no decision line."
  @spec summary(Auto.result(), map()) :: [String.t()]
  def summary(result, pr) do
    rules =
      for r <- result.rules,
          do: "- #{if r.ok, do: "PASS", else: "FAIL"} **#{r.name}:** #{r.detail}"

    [verdict(result), "" | rules] ++ decision_note(result.lane, pr["body"] || "")
  end

  defp verdict(%{lane: :auto, class: class}),
    do: "### Auto lane: yes (#{class_name(class)}), the bot merges this head sha"

  defp verdict(_result), do: "### Auto lane: no, a founder reviews and merges"

  defp decision_note(:normal, body) do
    if String.starts_with?(String.trim_leading(body), @deciding),
      do: [],
      else: ["", "::warning::This PR needs a founder: start its body with `#{@deciding} ...`."]
  end

  defp decision_note(:auto, _body), do: []

  @doc "The dry-run table: the lane and class each merged pull request would have got."
  @spec history_table(Lanes.t(), [map()], git()) :: String.t()
  def history_table(lanes, prs, git) do
    rows =
      for pr <- prs do
        oid = get_in(pr, ["mergeCommit", "oid"])
        files = changed_files(git, "#{oid}^1", oid)
        result = Auto.check(lanes, input(pr, files, pr["checks"] || []))
        "| ##{pr["number"]} | #{escape(pr["title"])} | #{lane_name(result)} | #{why(result)} |"
      end

    Enum.join(["| PR | Title | Would get | Why |", "|---|---|---|---|" | rows], "\n")
  end

  defp lane_name(%{lane: :auto, class: class}), do: "**auto** (#{class_name(class)})"
  defp lane_name(_result), do: "founder"

  defp why(%{lane: :auto}), do: "every rule passes"

  defp why(%{rules: rules}),
    do: rules |> Enum.reject(& &1.ok) |> Enum.map_join("; ", &"#{&1.name}: #{escape(&1.detail)}")

  defp class_name(:docs_only), do: "docs-only"
  defp class_name(:health_history), do: "health-history"
  defp class_name(nil), do: "none"

  defp escape(text), do: String.replace(text || "", "|", "\\|")

  @doc "The changed files between `from` and `to`, as `{status, path}` (renames as delete + add)."
  @spec changed_files(git(), String.t(), String.t()) :: [Auto.file()]
  def changed_files(git, from, to) do
    case git.(["diff", "--name-status", "--no-renames", from, to]) do
      {out, 0} ->
        for line <- String.split(out, "\n", trim: true),
            [status, path] <- [String.split(line, "\t", parts: 2)],
            do: {String.first(status), path}

      {out, status} ->
        raise "git diff #{from} #{to} failed (#{status}): #{out}"
    end
  end

  defp read_json(path), do: path |> File.read!() |> SecurityCLI.decode_pr()
end

defmodule TalesForge.Ops.Deploy.Lanes.Normal do
  @moduledoc """
  The **normal** deploy lane ships a merge to production by itself
  (Fredrik, 2026-12-02: "my merge is the approval"): after green CI on `main`,
  `deploy-lanes.yml` deploys it through `production-security`, smokes
  production and rolls back on failure. This module is the two checks that
  decide whether a normal merge ships that way. Both look at everything
  production would get (`deployed/production`..the merge), not only the last
  merge.

    1. **Something to ship.** At least one changed file is not under `docs/`
       or `test/` and is not a Markdown file. A docs-only merge (and the
       rolling code-health PR) does not start a production deploy.
    2. **Package guard (Fredrik, 2026-11-23).** The dependencies are unchanged
       except for version changes of existing Hex packages (majors included).
       An added or removed package, or a git or other non-hex ref (in
       `mix.lock` or in the deps of `mix.exs`), is not shipped by itself: it
       stays on Fredrik's list and he starts the deploy.

  Plain Elixir standard library only: the workflow loads this with `elixir`
  (`.github/scripts/normal_lane.exs`, no deps, no compile). It reuses
  `TalesForge.Ops.Deploy.Lanes.Security` for the lock.

      iex> TalesForge.Ops.Deploy.Lanes.Normal.ships_something?(["docs/a.md", "test/a_test.exs", "README.md"])
      false
      iex> TalesForge.Ops.Deploy.Lanes.Normal.ships_something?(["docs/a.md", "lib/a.ex"])
      true
  """

  alias TalesForge.Ops.Deploy.Lanes.Security
  alias TalesForge.Ops.Deploy.Lanes.Shell

  @typedoc "Both sides of the dependency files and the files changed since production."
  @type input :: %{
          files: [String.t()],
          old_lock: String.t() | nil,
          new_lock: String.t() | nil,
          old_mix_exs: String.t() | nil,
          new_mix_exs: String.t() | nil
        }

  @typedoc "`ship` is true when the normal lane deploys; `reasons` explains a false."
  @type result :: %{ship: boolean(), reasons: [String.t()]}

  @doc "Runs both checks. `reasons` is empty when `ship` is true."
  @spec check(input()) :: result()
  def check(input) do
    reasons =
      Enum.reject(
        [nothing_to_ship(input.files) | package_reasons(input)],
        &is_nil/1
      )

    %{ship: reasons == [], reasons: reasons}
  end

  @doc "True when some changed file is not docs, tests or Markdown."
  @spec ships_something?([String.t()]) :: boolean()
  def ships_something?(files), do: Enum.any?(files, &runtime_file?/1)

  defp runtime_file?("docs/" <> _), do: false
  defp runtime_file?("test/" <> _), do: false
  defp runtime_file?(path), do: not String.ends_with?(path, ".md")

  defp nothing_to_ship(files) do
    if ships_something?(files),
      do: nil,
      else: "Only docs, tests or Markdown changed since production: nothing to deploy."
  end

  defp package_reasons(%{old_lock: old, new_lock: new} = input)
       when is_binary(old) and is_binary(new) do
    lock =
      try do
        bad = old |> Security.lock_changes(new) |> Enum.reject(&Security.existing_hex_change?/1)

        if bad == [],
          do: nil,
          else:
            "Package guard: " <>
              Security.describe_changes(bad) <>
              " Added or removed packages " <>
              "and git or other refs stay on a founder's list."
      rescue
        ArgumentError -> "Package guard: `mix.lock` could not be parsed."
      end

    [lock, mix_exs_reason(input.old_mix_exs, input.new_mix_exs)]
  end

  defp package_reasons(_input), do: ["Package guard: `mix.lock` is missing on one side."]

  defp mix_exs_reason(old, new) when is_binary(old) and is_binary(new) do
    added = MapSet.difference(deps(new), deps(old))
    removed = MapSet.difference(deps(old), deps(new))
    refs = MapSet.difference(non_hex_lines(new), non_hex_lines(old))

    cond do
      MapSet.size(added) + MapSet.size(removed) > 0 ->
        "Package guard: deps in `mix.exs` added (#{join(added)}) or removed (#{join(removed)})."

      MapSet.size(refs) > 0 ->
        "Package guard: a git, path or other non-hex ref was added in `mix.exs`."

      true ->
        nil
    end
  end

  defp mix_exs_reason(_old, _new), do: "Package guard: `mix.exs` is missing on one side."

  # `{:name,` at the start of a line. Wider than the deps list on purpose: a
  # false hit only keeps a deploy on a founder's list.
  defp deps(text) do
    ~r/^\s*\{:([a-z0-9_]+),/m
    |> Regex.scan(text, capture: :all_but_first)
    |> MapSet.new(fn [name] -> name end)
  end

  defp non_hex_lines(text) do
    text
    |> String.split("\n")
    |> Enum.filter(&Regex.match?(~r/\b(git|github|path|repo|organization):/, &1))
    |> MapSet.new(&String.trim/1)
  end

  defp join(set), do: set |> Enum.sort() |> Enum.join(", ")

  @doc """
  Entry point of `.github/scripts/normal_lane.exs`:

      elixir .github/scripts/normal_lane.exs --sha <merge sha> --production <sha production runs>

  Writes `ship=true|false` to `$GITHUB_OUTPUT` and the reasons to
  `$GITHUB_STEP_SUMMARY` and stdout. Any error (an unknown production commit,
  a production commit that is not an ancestor, a failing `git`) is `ship=false`,
  so the merge waits for a founder.
  """
  @spec main([String.t()]) :: :ok
  def main(argv) do
    {opts, _rest, _invalid} =
      OptionParser.parse(argv, strict: [sha: :string, production: :string])

    result = decide(opts[:sha], String.trim(opts[:production] || ""))
    emit(result)
  end

  defp decide(sha, production) when is_binary(sha) and production != "" do
    with {_, 0} <- Shell.git(["merge-base", "--is-ancestor", production, sha]),
         {files, 0} <- Shell.git(["diff", "--name-only", "--no-renames", production, sha]) do
      check(%{
        files: String.split(files, "\n", trim: true),
        old_lock: show(production, "mix.lock"),
        new_lock: show(sha, "mix.lock"),
        old_mix_exs: show(production, "mix.exs"),
        new_mix_exs: show(sha, "mix.exs")
      })
    else
      _ -> held("Production's commit is not an ancestor of this merge (or git failed).")
    end
  end

  defp decide(_sha, _production),
    do: held("Production's commit is unknown (no `deployed/production` tag).")

  defp held(reason), do: %{ship: false, reasons: [reason]}

  defp show(rev, path) do
    case Shell.git(["show", "#{rev}:#{path}"]) do
      {text, 0} -> text
      _ -> nil
    end
  end

  defp emit(%{ship: ship, reasons: reasons}) do
    markdown =
      if ship,
        do:
          "### Normal lane: ships by itself\n\nThe package guard passed and there is code to ship.\n",
        else:
          "### Normal lane: waits for a founder\n\n" <>
            Enum.map_join(reasons, "\n", &"- #{&1}") <>
            "\n\nStart it by hand: `gh workflow run deploy-production.yml -f sha=<sha>`.\n"

    IO.puts(markdown)
    Shell.append_env("GITHUB_OUTPUT", "ship=#{ship}\n")
    Shell.append_env("GITHUB_STEP_SUMMARY", markdown)
  end
end
