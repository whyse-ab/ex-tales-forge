defmodule TalesForge.Ops.Deploy.Lanes do
  @moduledoc """
  Which deploy lane a merge to `main` takes, and the boundary between game and
  admin code (`docs/decisions.md`, 2026-10-09, "A fast deploy
  lane for admin work").

  The lists live in one file, `.github/deploy-lanes.txt`:

    * `[admin]`: costs, playtest admin and `/team` files. When every
      file changed since the commit production runs is on this list, the merge
      takes the **admin** lane: playtest and production are both deployed
      automatically (`.github/workflows/playtest.yml`).
    * `[game]`: game engine code. It must never depend on an `[admin]` file.
    * `[wiring]`: shared files allowed to name `[admin]` modules (the router,
      the application). Every other shared file must not depend on them either.
    * `[founder]`: paths that always need a founder's review before a merge
      (migrations and data, SQL, deps, deploy config, CI). A pull request that
      touches one never takes the auto merge lane (`TalesForge.Ops.Deploy.Lanes.Auto`).

  Anything not on `[admin]` (game, shared, CI, docs, unknown files) takes the
  **normal** lane: a founder's merge is the approval (2026-12-02), so it ships to
  production by itself through `production-security`, then the production smoke
  check, then a rollback on failure, when `TalesForge.Ops.Deploy.Lanes.Normal` says so
  (code to ship, package guard); otherwise a founder starts the deploy.
  A merge with both admin and other files is normal. A dependency bump that
  fixes an advisory can take the **security** lane instead
  (`TalesForge.Ops.Deploy.Lanes.Security`).

  This module uses only Elixir's standard library, so the deploy workflow can
  load it with plain `elixir` (`.github/scripts/deploy_lane.exs`), without deps
  or a compiled app.

  Patterns: `dir/` matches everything under `dir`, `*` any characters within one
  path segment, `**` any characters across segments; anything else is an exact
  path.

      iex> lanes = TalesForge.Ops.Deploy.Lanes.parse("[admin]\\npriv/team/\\n[game]\\nlib/game/*.ex\\n")
      iex> TalesForge.Ops.Deploy.Lanes.classify(lanes, ["priv/team/data.json"]).lane
      :admin
      iex> TalesForge.Ops.Deploy.Lanes.classify(lanes, ["priv/team/data.json", "lib/game/turn.ex"]).lane
      :normal
  """

  @default_path ".github/deploy-lanes.txt"
  @sections %{
    "admin" => :admin,
    "game" => :game,
    "wiring" => :wiring,
    "founder" => :founder
  }

  @typedoc "A deploy lane: `:admin` deploys production through the reviewer gate's fast lane, `:normal` ships by itself when `TalesForge.Ops.Deploy.Lanes.Normal` allows it."
  @type lane :: :admin | :normal

  @typedoc "One pattern from the lanes file, with the regex it compiles to."
  @type pattern :: %{source: String.t(), regex: Regex.t()}

  @typedoc "The parsed lanes file."
  @type t :: %{
          admin: [pattern()],
          game: [pattern()],
          wiring: [pattern()],
          founder: [pattern()]
        }

  @typedoc "The lane of a set of changed files, with the files split by list."
  @type classification :: %{lane: lane(), admin: [String.t()], other: [String.t()]}

  @typedoc "A file-level dependency: `from` references a module defined in `to`."
  @type edge :: {from :: String.t(), to :: String.t()}

  @doc "The lanes file, relative to the repo root."
  @spec default_path() :: String.t()
  def default_path, do: @default_path

  @doc "Reads and parses the lanes file (raises when it is missing or malformed)."
  @spec load(Path.t()) :: t()
  def load(path \\ @default_path), do: path |> File.read!() |> parse()

  @doc """
  Parses the lanes file. Raises `ArgumentError` on an unknown section, a pattern
  before the first section, or an `[admin]` list that is empty.
  """
  @spec parse(String.t()) :: t()
  def parse(text) when is_binary(text) do
    {reversed, _section} =
      text
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.reduce({%{admin: [], game: [], wiring: [], founder: []}, nil}, &parse_line/2)

    lanes = Map.new(reversed, fn {key, patterns} -> {key, Enum.reverse(patterns)} end)

    if lanes.admin == [] do
      raise ArgumentError, "deploy lanes: the [admin] list is empty"
    end

    lanes
  end

  defp parse_line({line, number}, {lanes, section}) do
    case line |> String.replace(~r/#.*$/, "") |> String.trim() do
      "" ->
        {lanes, section}

      "[" <> rest ->
        name = String.trim_trailing(rest, "]")

        case Map.fetch(@sections, name) do
          {:ok, key} -> {lanes, key}
          :error -> raise ArgumentError, "deploy lanes line #{number}: unknown section [#{name}]"
        end

      pattern when section == nil ->
        raise ArgumentError,
              "deploy lanes line #{number}: #{inspect(pattern)} is not under a [section]"

      pattern ->
        {Map.update!(lanes, section, &[compile(pattern) | &1]), section}
    end
  end

  @doc """
  Compiles one pattern.

      iex> TalesForge.Ops.Deploy.Lanes.compile("lib/team_*.ex").regex |> Regex.match?("lib/team_art.ex")
      true
  """
  @spec compile(String.t()) :: pattern()
  def compile(source) do
    body =
      source
      |> String.split("**")
      |> Enum.map_join(".*", fn part ->
        part |> String.split("*") |> Enum.map_join("[^/]*", &Regex.escape/1)
      end)

    tail = if String.ends_with?(source, "/"), do: ".*", else: ""
    %{source: source, regex: Regex.compile!("\\A" <> body <> tail <> "\\z")}
  end

  @doc "True when `path` matches one of `patterns`."
  @spec matches?([pattern()], String.t()) :: boolean()
  def matches?(patterns, path), do: Enum.any?(patterns, &Regex.match?(&1.regex, path))

  @doc "True when `path` is on the `[admin]` list."
  @spec admin?(t(), String.t()) :: boolean()
  def admin?(lanes, path), do: matches?(lanes.admin, path)

  @doc "True when `path` is on the `[founder]` list (always needs a founder's review)."
  @spec founder?(t(), String.t()) :: boolean()
  def founder?(lanes, path), do: matches?(lanes.founder, path)

  @doc """
  The lane for a set of changed files: `:admin` only when there is at least one
  file and every file is on the `[admin]` list; otherwise `:normal`.
  """
  @spec classify(t(), [String.t()]) :: classification()
  def classify(lanes, files) do
    files = files |> Enum.reject(&(&1 == "")) |> Enum.uniq() |> Enum.sort()
    {admin, other} = Enum.split_with(files, &admin?(lanes, &1))
    lane = if admin != [] and other == [], do: :admin, else: :normal
    %{lane: lane, admin: admin, other: other}
  end

  @doc """
  The file-level edges of `mix xref graph --format dot`, as `{from, to}` pairs.
  Lines without an arrow (files with no dependencies) are skipped.
  """
  @spec parse_xref_dot(String.t()) :: [edge()]
  def parse_xref_dot(dot) do
    ~r/^\s*"([^"]+)"\s*->\s*"([^"]+)"/m
    |> Regex.scan(dot, capture: :all_but_first)
    |> Enum.map(fn [from, to] -> {from, to} end)
    |> Enum.uniq()
  end

  @doc """
  The dependency edges that break the admin boundary: a non-admin file (game or
  shared) that depends on an `[admin]` file, unless it is on `[wiring]`. Admin
  files may depend on anything. Game violations come first.
  """
  @spec boundary_violations(t(), [edge()]) :: [
          %{kind: :game | :shared, from: String.t(), to: String.t()}
        ]
  def boundary_violations(lanes, edges) do
    edges
    |> Enum.filter(fn {from, to} ->
      admin?(lanes, to) and not admin?(lanes, from) and not matches?(lanes.wiring, from)
    end)
    |> Enum.map(fn {from, to} ->
      %{kind: if(matches?(lanes.game, from), do: :game, else: :shared), from: from, to: to}
    end)
    |> Enum.sort_by(&{&1.kind != :game, &1.from, &1.to})
  end

  @doc "The patterns of `lanes` (`:admin`, `:game`, `:wiring` or `:founder`) that match none of `files`."
  @spec unused_patterns(t(), :admin | :game | :wiring | :founder, [String.t()]) :: [String.t()]
  def unused_patterns(lanes, key, files) do
    for pattern <- Map.fetch!(lanes, key),
        not Enum.any?(files, &Regex.match?(pattern.regex, &1)),
        do: pattern.source
  end
end

defmodule TalesForge.Ops.Deploy.Lanes.Shell do
  @moduledoc """
  The small process and environment helpers the deploy lane CLIs share: run
  git, write to a GitHub Actions file named by an environment variable, and
  read an optional string input. The lane CLIs (`TalesForge.Ops.Deploy.Lanes.CLI`,
  `TalesForge.Ops.Deploy.Lanes.AutoCLI`, `TalesForge.Ops.Deploy.Lanes.SecurityCLI`,
  `TalesForge.Ops.Deploy.Lanes.Normal`) call these instead of keeping private
  copies; `TalesForge.Ops.Deploy.Lanes.ShellGuardTest` fails on a new copy.
  """

  @doc """
  Runs `git` with `args` in the current directory and returns
  `{output, exit_status}`, stderr merged into the output.
  """
  @spec git([String.t()]) :: {String.t(), non_neg_integer()}
  def git(args), do: System.cmd("git", args, stderr_to_stdout: true)

  @doc """
  Appends `text` to the file named by the environment variable `var` (such as
  `GITHUB_OUTPUT` or `GITHUB_STEP_SUMMARY`). Returns `:ok` and does nothing
  when the variable is unset or empty, as it is outside GitHub Actions.
  Raises when the file cannot be written.
  """
  @spec append_env(String.t(), iodata()) :: :ok
  def append_env(var, text) do
    case System.get_env(var) do
      nil -> :ok
      "" -> :ok
      path -> File.write!(path, text, [:append])
    end
  end

  @doc """
  Returns `value` trimmed, or `nil` when it is `nil` or only whitespace.

      iex> TalesForge.Ops.Deploy.Lanes.Shell.blank_to_nil("  abc123 ")
      "abc123"
      iex> TalesForge.Ops.Deploy.Lanes.Shell.blank_to_nil("   ")
      nil
      iex> TalesForge.Ops.Deploy.Lanes.Shell.blank_to_nil(nil)
      nil
  """
  @spec blank_to_nil(String.t() | nil) :: String.t() | nil
  def blank_to_nil(nil), do: nil

  def blank_to_nil(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end
end

defmodule TalesForge.Ops.Deploy.Lanes.CLI do
  @moduledoc """
  Picks the deploy lane of a commit on `main` for `.github/workflows/playtest.yml`
  (run through `.github/scripts/deploy_lane.exs`, plain `elixir`, no deps).

      elixir .github/scripts/deploy_lane.exs --sha <merge sha> --production <sha production runs>
      elixir .github/scripts/deploy_lane.exs --files lib/a.ex priv/team/data.json

  With `--sha`, the lane is `admin` only when both are admin-only:

    1. the merge itself: the files it changed against its first parent, and
    2. everything production would get: the files changed between the commit
       production runs (`--production`, the `deployed/production` tag) and the
       merge. Without this, an admin merge could carry an earlier game merge
       that still waits for a founder's Approve.

  An unknown production commit, one that is not an ancestor of the merge, or a
  merge production already runs gives `normal`. The lane goes to
  `$GITHUB_OUTPUT` (`lane=admin|normal`), a Markdown summary to
  `$GITHUB_STEP_SUMMARY` when those are set, and both to stdout.

  `--files` classifies the given paths (for trying the list by hand).
  """

  alias TalesForge.Ops.Deploy.Lanes
  alias TalesForge.Ops.Deploy.Lanes.Shell

  @max_listed 40

  defmodule Run do
    @moduledoc """
    What a lane decision reads: the lane lists and `git`, a function that runs a
    git command (argument list) and returns `{output, exit_status}`.
    """
    @enforce_keys [:lanes, :git]
    defstruct [:lanes, :git]

    @typedoc "The lane lists and the git runner."
    @type t :: %__MODULE__{
            lanes: TalesForge.Ops.Deploy.Lanes.t(),
            git: ([String.t()] -> {String.t(), non_neg_integer()})
          }
  end

  @typedoc "The lane decision with its reasons, as Markdown lines for the run summary."
  @type result :: %{lane: Lanes.lane(), summary: [String.t()]}

  @doc "Entry point: parses `argv`, prints the result and writes the GitHub Actions outputs."
  @spec main([String.t()]) :: :ok
  def main(argv) do
    {opts, files, _invalid} =
      OptionParser.parse(argv,
        strict: [sha: :string, production: :string, lanes: :string, files: :boolean]
      )

    lanes = Lanes.load(opts[:lanes] || Lanes.default_path())

    result =
      if opts[:sha] do
        decide(
          %Run{lanes: lanes, git: &Shell.git/1},
          opts[:sha],
          Shell.blank_to_nil(opts[:production])
        )
      else
        decide_files(lanes, files)
      end

    emit(result)
  end

  @doc """
  The lane of merge `sha` given the commit production runs (`nil` when unknown),
  with the lane lists and git runner in `run` (`t:Run.t/0`).
  """
  @spec decide(Run.t(), String.t(), String.t() | nil) :: result()
  def decide(%Run{lanes: lanes, git: git} = run, sha, production) do
    merge = Lanes.classify(lanes, changed_files(git, ["#{sha}^1", sha]))
    merge_lines = ["**This merge** (`#{short(sha)}` against its parent): " <> describe(merge)]

    {since_lane, since_lines} = since_production(run, sha, production)
    lane = if merge.lane == :admin and since_lane == :admin, do: :admin, else: :normal

    %{lane: lane, summary: [heading(lane), "" | merge_lines ++ since_lines] ++ outcome(lane, sha)}
  end

  defp since_production(_run, _sha, nil) do
    {:normal,
     [
       "**Production:** its commit is unknown (no `deployed/production` tag yet; the next " <>
         "\"Deploy to production\" run sets it), so this merge cannot take the admin lane."
     ]}
  end

  defp since_production(%Run{lanes: lanes, git: git}, sha, production) do
    cond do
      production == sha ->
        {:normal, ["**Production** already runs `#{short(sha)}`."]}

      elem(git.(["merge-base", "--is-ancestor", production, sha]), 1) != 0 ->
        {:normal,
         [
           "**Production** runs `#{short(production)}`, which is not an ancestor of this merge " <>
             "(a rollback or another branch), so this merge cannot take the admin lane."
         ]}

      true ->
        since = Lanes.classify(lanes, changed_files(git, [production, sha]))

        {since.lane,
         ["**Since production** (`#{short(production)}`..`#{short(sha)}`): " <> describe(since)]}
    end
  end

  @doc "The lane of a plain list of changed files."
  @spec decide_files(Lanes.t(), [String.t()]) :: result()
  def decide_files(lanes, files) do
    result = Lanes.classify(lanes, files)
    %{lane: result.lane, summary: [heading(result.lane), "", "**Files:** " <> describe(result)]}
  end

  defp changed_files(git, range) do
    case git.(["diff", "--name-only", "--no-renames" | range]) do
      {out, 0} -> String.split(out, "\n", trim: true)
      {out, status} -> raise "git diff #{Enum.join(range, " ")} failed (#{status}): #{out}"
    end
  end

  defp describe(%{admin: [], other: []}), do: "no files changed."

  defp describe(%{lane: :admin, admin: admin}),
    do: "#{length(admin)} file(s), all on the admin list.\n\n" <> list(admin)

  defp describe(%{admin: admin, other: other}) do
    "#{length(other)} file(s) not on the admin list (#{length(admin)} on it).\n\n" <> list(other)
  end

  defp list(files) do
    {shown, rest} = Enum.split(files, @max_listed)
    listed = Enum.map_join(shown, "\n", &"- `#{&1}`")
    if rest == [], do: listed, else: listed <> "\n- … and #{length(rest)} more"
  end

  defp heading(:admin), do: "### Deploy lane: admin (fast lane)"
  defp heading(:normal), do: "### Deploy lane: normal"

  defp outcome(:admin, _sha) do
    [
      "",
      "Playtest and production deploy automatically: production goes through \"Verify commit\" " <>
        "(on main, Test and Dialyzer green) and deploys only while this is still the tip of main."
    ]
  end

  defp outcome(:normal, sha) do
    [
      "",
      "A founder's merge is the approval (2026-12-02): it ships by itself when the package guard passes (\"Normal lane ships by itself?\"), else a founder starts it:",
      "",
      "    gh workflow run deploy-production.yml -f sha=#{sha}"
    ]
  end

  defp emit(%{lane: lane, summary: summary}) do
    markdown = Enum.join(summary, "\n") <> "\n"
    IO.puts(markdown)
    Shell.append_env("GITHUB_OUTPUT", "lane=#{lane}\n")
    Shell.append_env("GITHUB_STEP_SUMMARY", markdown)
  end

  defp short(sha), do: String.slice(sha, 0, 7)
end
