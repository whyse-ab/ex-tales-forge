defmodule TalesForge.Ops.Deploy.Lanes.Security do
  @moduledoc """
  The **security** deploy lane (`docs/decisions.md`,
  2026-10-11, "Security-bump lane"): a dependency bump that fixes a published
  advisory ships to playtest, passes a smoke check and goes to production
  without a founder OK.

  A pull request qualifies only when all of these are true:

    1. **Lock only.** It changes `mix.lock` and, optionally, version
       requirements in the deps of `mix.exs`. No other file changes.
    2. **Existing hex packages only.** Every change in `mix.lock` is a
       version change of a package already present on both sides, and both
       sides are hex (not a git or other ref). Added or removed packages,
       and added or changed git refs, take the normal lane. A major bump of
       an existing hex package qualifies (Fredrik, 2026-11-23).
    3. **Advisory.** It has the label `security` or a title that starts with
       `security:`, and its title or body names an advisory id (`CVE-…`,
       `GHSA-…` or `EEF-CVE-…`).
    4. **CI is green** (the caller checks Test and Dialyzer and passes the
       answer in).

  When one check fails, the pull request takes the normal lane; `check/1`
  gives every reason.

  This module uses only Elixir's standard library, so the workflows load it
  with plain `elixir` (`.github/scripts/security_lane.exs`).

      iex> old = ~s(%{"plug": {:hex, :plug, "1.18.0", "x", [:mix], [], "hexpm", "y"}})
      iex> new = ~s(%{"plug": {:hex, :plug, "1.18.1", "x", [:mix], [], "hexpm", "y"}})
      iex> TalesForge.Ops.Deploy.Lanes.Security.lock_changes(old, new)
      [%{package: "plug", from: "1.18.0", to: "1.18.1", same_major: true}]
  """

  @lock "mix.lock"
  @mix_exs "mix.exs"

  @advisory ~r/\b(?:EEF-CVE-\d{4}-\d+|CVE-\d{4}-\d{4,}|GHSA(?:-[23456789cfghjmpqrvwx]{4}){3})\b/i

  @typedoc "One package whose `mix.lock` entry changed (`nil` = absent on that side)."
  @type change :: %{
          package: String.t(),
          from: String.t() | nil,
          to: String.t() | nil,
          same_major: boolean()
        }

  @typedoc "One rule and its result, for the run summary."
  @type rule :: %{name: String.t(), ok: boolean(), detail: String.t()}

  @typedoc "What `check/1` needs: the files changed, both sides of `mix.lock` and `mix.exs`, and the PR."
  @type input :: %{
          files: [String.t()],
          old_lock: String.t() | nil,
          new_lock: String.t() | nil,
          old_mix_exs: String.t() | nil,
          new_mix_exs: String.t() | nil,
          title: String.t(),
          body: String.t(),
          labels: [String.t()],
          ci_green: boolean()
        }

  @typedoc "The lane and the rules behind it."
  @type result :: %{lane: :security | :normal, rules: [rule()], changes: [change()]}

  @doc "Checks every rule. The lane is `:security` only when all of them pass."
  @spec check(input()) :: result()
  def check(input) do
    changes = safe_lock_changes(input.old_lock, input.new_lock)

    rules = [
      files_rule(input),
      packages_rule(changes),
      advisory_rule(input),
      %{
        name: "CI is green",
        ok: input.ci_green == true,
        detail:
          if(input.ci_green == true,
            do: "Test and Dialyzer passed.",
            else: "Test or Dialyzer did not pass."
          )
      }
    ]

    lane = if Enum.all?(rules, & &1.ok), do: :security, else: :normal
    %{lane: lane, rules: rules, changes: if(is_list(changes), do: changes, else: [])}
  end

  @doc "The advisory ids named in `text`, upper case, without duplicates."
  @spec advisory_ids(String.t() | nil) :: [String.t()]
  def advisory_ids(nil), do: []

  def advisory_ids(text) do
    @advisory |> Regex.scan(text) |> Enum.map(fn [id] -> String.upcase(id) end) |> Enum.uniq()
  end

  @doc """
  The packages whose entry differs between two `mix.lock` texts. Raises
  `ArgumentError` when a text is not a lock file.
  """
  @spec lock_changes(String.t(), String.t()) :: [change()]
  def lock_changes(old, new) do
    old = parse_lock(old)
    new = parse_lock(new)

    (Map.keys(old) ++ Map.keys(new))
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.reject(&(Map.get(old, &1) == Map.get(new, &1)))
    |> Enum.map(fn package ->
      from = Map.get(old, package)
      to = Map.get(new, package)
      %{package: package, from: from, to: to, same_major: same_major?(from, to)}
    end)
  end

  @doc """
  Parses `mix.lock` into `%{package => version}` without evaluating it. A git
  dependency gives its ref (`"git:<ref>"`).

      iex> TalesForge.Ops.Deploy.Lanes.Security.parse_lock(~s(%{"a": {:hex, :a, "1.0.0", "h", [:mix], [], "hexpm", "o"}}))
      %{"a" => "1.0.0"}
  """
  @spec parse_lock(String.t()) :: %{String.t() => String.t()}
  def parse_lock(text) do
    case Code.string_to_quoted(text, emit_warnings: false) do
      {:ok, {:%{}, _, pairs}} -> Map.new(pairs, &lock_entry/1)
      _ -> raise ArgumentError, "not a mix.lock file"
    end
  end

  defp lock_entry({name, {:{}, _, [:hex, _app, version | _]}}) when is_binary(version),
    do: {to_string(name), version}

  defp lock_entry({name, {:{}, _, [:git, _url, ref | _]}}) when is_binary(ref),
    do: {to_string(name), "git:" <> ref}

  defp lock_entry({name, other}), do: {to_string(name), "other:" <> inspect(other)}

  @doc """
  True when `to` keeps the major version of `from` (for `0.x`, the minor too).
  An added or removed package, or a version that is not SemVer, gives false.

      iex> TalesForge.Ops.Deploy.Lanes.Security.same_major?("1.4.2", "1.9.0")
      true
      iex> TalesForge.Ops.Deploy.Lanes.Security.same_major?("1.4.2", "2.0.0")
      false
      iex> TalesForge.Ops.Deploy.Lanes.Security.same_major?("0.5.1", "0.6.0")
      false
  """
  @spec same_major?(String.t() | nil, String.t() | nil) :: boolean()
  def same_major?(from, to) when is_binary(from) and is_binary(to) do
    with {:ok, a} <- Version.parse(from), {:ok, b} <- Version.parse(to) do
      a.major == b.major and (a.major > 0 or a.minor == b.minor)
    else
      _ -> false
    end
  end

  def same_major?(_from, _to), do: false

  @doc """
  True when two `mix.exs` texts differ only in the version requirements of
  deps (the string right after `{:name,`, such as `"~> 1.2"`).

      iex> TalesForge.Ops.Deploy.Lanes.Security.only_version_pins?(~s({:plug, "~> 1.18"}), ~s({:plug, "~> 1.19"}))
      true
      iex> TalesForge.Ops.Deploy.Lanes.Security.only_version_pins?(~s(version: "0.1.0"), ~s(version: "0.2.0"))
      false
  """
  @spec only_version_pins?(String.t(), String.t()) :: boolean()
  def only_version_pins?(old, new), do: mask_versions(old) == mask_versions(new)

  defp mask_versions(text) do
    Regex.replace(~r/(\{:\w+,\s*)"[^"\n]*"/, text, ~S(\1"<version>"))
  end

  defp files_rule(%{files: files} = input) do
    files = Enum.uniq(files)
    others = files -- [@lock, @mix_exs]

    cond do
      @lock not in files ->
        rule("Only mix.lock (and mix.exs pins) change", false, "`mix.lock` does not change.")

      others != [] ->
        rule(
          "Only mix.lock (and mix.exs pins) change",
          false,
          "Other files change: " <> Enum.map_join(others, ", ", &"`#{&1}`") <> "."
        )

      @mix_exs in files and
          not only_version_pins?(input.old_mix_exs || "", input.new_mix_exs || "") ->
        rule(
          "Only mix.lock (and mix.exs pins) change",
          false,
          "`mix.exs` changes more than version requirements."
        )

      true ->
        rule(
          "Only mix.lock (and mix.exs pins) change",
          true,
          Enum.map_join(files, ", ", &"`#{&1}`") <> "."
        )
    end
  end

  defp packages_rule({:error, message}),
    do: rule("Only existing hex packages change", false, message)

  defp packages_rule([]),
    do: rule("Only existing hex packages change", false, "No package version changes.")

  defp packages_rule(changes) do
    case Enum.reject(changes, &existing_hex_change?/1) do
      [] ->
        rule("Only existing hex packages change", true, describe_changes(changes))

      bad ->
        rule(
          "Only existing hex packages change",
          false,
          "Needs a founder OK: " <> describe_changes(bad)
        )
    end
  end

  defp advisory_rule(input) do
    labelled = "security" in Enum.map(input.labels, &String.downcase/1)

    prefixed =
      input.title
      |> String.trim_leading()
      |> String.downcase()
      |> String.starts_with?("security:")

    ids = advisory_ids(input.title <> "\n" <> (input.body || ""))

    cond do
      not (labelled or prefixed) ->
        rule(
          "It references an advisory",
          false,
          "No label `security` and no title prefix `security:`."
        )

      ids == [] ->
        rule(
          "It references an advisory",
          false,
          "No advisory id (CVE, GHSA or EEF-CVE) in the title or body."
        )

      true ->
        rule("It references an advisory", true, Enum.join(ids, ", ") <> ".")
    end
  end

  @doc """
  True when a lock change is a version bump of a package present on both
  sides, and both sides are hex (majors included). Added or removed packages,
  and git or other refs, are false.
  """
  @spec existing_hex_change?(change()) :: boolean()
  def existing_hex_change?(%{from: from, to: to}) when is_binary(from) and is_binary(to),
    do: hex_source?(from) and hex_source?(to)

  def existing_hex_change?(_change), do: false

  defp hex_source?("git:" <> _ref), do: false
  defp hex_source?("other:" <> _other), do: false
  defp hex_source?(version) when is_binary(version), do: true

  @doc "The packages as `name old -> new` (`added`/`removed` for one side)."
  @spec describe_changes([change()]) :: String.t()
  def describe_changes(changes) do
    Enum.map_join(changes, ", ", fn
      %{package: p, from: nil, to: to} -> "#{p} added (#{to})"
      %{package: p, from: from, to: nil} -> "#{p} removed (#{from})"
      %{package: p, from: from, to: to} -> "#{p} #{from} -> #{to}"
    end) <> "."
  end

  defp safe_lock_changes(old, new) when is_binary(old) and is_binary(new) do
    lock_changes(old, new)
  rescue
    ArgumentError -> {:error, "`mix.lock` could not be parsed."}
  end

  defp safe_lock_changes(_old, _new), do: {:error, "`mix.lock` is missing on one side."}

  defp rule(name, ok, detail), do: %{name: name, ok: ok, detail: detail}
end

defmodule TalesForge.Ops.Deploy.Lanes.SecurityAudit do
  @moduledoc """
  Helpers for the hourly security-audit bump
  (`.github/workflows/security-audit.yml`): which packages to unlock, whether
  a lock reached a patched version, and whether two locks differ.

  Standard library only, so `.github/scripts/security_lane.exs` can load it
  with plain `elixir`.
  """

  alias TalesForge.Ops.Deploy.Lanes.Security

  @doc "The locked version of `package`, or `nil` when it is absent."
  @spec lock_version(String.t(), String.t()) :: String.t() | nil
  def lock_version(text, package), do: Map.get(Security.parse_lock(text), package)

  @doc """
  True when the locked version of `package` is at least one of `patched`
  (SemVer, inclusive).
  """
  @spec reaches_patched?(String.t(), String.t(), [String.t()]) :: boolean()
  def reaches_patched?(text, package, patched) when is_list(patched) do
    case lock_version(text, package) do
      nil -> false
      version -> version_reaches?(version, patched)
    end
  end

  @doc """
  Packages to unlock so `package` can move: `package` itself, lock entries
  that depend on it (a parent requirement may cap it), and the packages it
  depends on that are already locked (a newer `package` may need them to
  move, as phoenix 1.8.17 needed phoenix_pubsub). Optional deps are skipped.
  """
  @spec unlock_neighbors(String.t(), String.t()) :: [String.t()]
  def unlock_neighbors(text, package) do
    graph = lock_dep_graph(text)
    locked = MapSet.new(Map.keys(graph))

    children =
      graph
      |> Map.get(package, [])
      |> Enum.filter(&MapSet.member?(locked, &1))

    parents = for {name, deps} <- graph, package in deps, do: name

    Enum.sort(Enum.uniq([package | children ++ parents]))
  end

  @doc "Each hex package in a lock file and the required (non-optional) packages it depends on."
  @spec lock_dep_graph(String.t()) :: %{String.t() => [String.t()]}
  def lock_dep_graph(text) do
    case Code.string_to_quoted(text, emit_warnings: false) do
      {:ok, {:%{}, _, pairs}} -> Map.new(pairs, &lock_deps_entry/1)
      _ -> raise ArgumentError, "not a mix.lock file"
    end
  end

  @doc """
  Whether `new` has a version change of an existing hex package relative to
  `old` (majors included). Added or removed packages, and git or other refs,
  are an error, same as the security lane.
  """
  @spec bump(String.t(), String.t()) :: {:ok | :error, String.t()}
  def bump(old, new) do
    changes = Security.lock_changes(old, new)
    desc = if changes == [], do: "no change", else: Security.describe_changes(changes)
    ok? = changes != [] and Enum.all?(changes, &Security.existing_hex_change?/1)
    {if(ok?, do: :ok, else: :error), desc}
  end

  @doc "Entry point for the bump, unlock-neighbors, lock-version and reaches commands."
  @spec main([String.t()]) :: :ok
  def main(["bump", old, new]) do
    {status, desc} = bump(File.read!(old), File.read!(new))
    IO.puts(desc)
    if status == :ok, do: :ok, else: System.halt(1)
  end

  def main(["unlock-neighbors", lock, package]) do
    lock
    |> File.read!()
    |> unlock_neighbors(package)
    |> Enum.join(" ")
    |> IO.puts()
  end

  def main(["lock-version", lock, package]) do
    case lock_version(File.read!(lock), package) do
      nil ->
        IO.puts(:stderr, "#{package} is not in #{lock}")
        System.halt(1)

      version ->
        IO.puts(version)
    end
  end

  def main(["reaches", lock, package | patched]) do
    if reaches_patched?(File.read!(lock), package, patched) do
      :ok
    else
      System.halt(1)
    end
  end

  def main(_argv) do
    IO.puts(
      :stderr,
      "usage: security_lane.exs bump|unlock-neighbors|lock-version|reaches (see TalesForge.Ops.Deploy.Lanes.SecurityAudit)"
    )

    System.halt(2)
  end

  defp version_reaches?(version, patched) do
    case Version.parse(version) do
      {:ok, current} -> Enum.any?(patched, &at_least?(current, &1))
      :error -> false
    end
  end

  defp at_least?(current, target) do
    case Version.parse(target) do
      {:ok, wanted} -> Version.compare(current, wanted) != :lt
      :error -> false
    end
  end

  defp lock_deps_entry({name, {:{}, _, [:hex, _, _, _, _, deps | _]}}) when is_list(deps),
    do: {to_string(name), Enum.flat_map(deps, &required_dep/1)}

  defp lock_deps_entry({name, _other}), do: {to_string(name), []}

  defp required_dep({:{}, _, [dep, _req, opts]}) when is_atom(dep) and is_list(opts) do
    if Keyword.get(opts, :optional, false), do: [], else: [to_string(dep)]
  end

  defp required_dep({dep, _req, opts}) when is_atom(dep) and is_list(opts) do
    if Keyword.get(opts, :optional, false), do: [], else: [to_string(dep)]
  end

  defp required_dep(_), do: []
end

defmodule TalesForge.Ops.Deploy.Lanes.SecurityCLI do
  @moduledoc """
  Decides the security lane (`TalesForge.Ops.Deploy.Lanes.Security`) for the
  workflows, through `.github/scripts/security_lane.exs` (plain `elixir`).

  Two modes:

      # A pull request, after its CI run (.github/workflows/security-lane.yml):
      elixir .github/scripts/security_lane.exs pr --base <base sha> --head <head sha> \\
        --pr <pr.json> --ci success

      # A merge on main, after its playtest deploy (.github/workflows/playtest.yml):
      elixir .github/scripts/security_lane.exs main --sha <merge sha> \\
        --production <sha production runs> --pr <pr.json> --ci success

      # Bump helpers (TalesForge.Ops.Deploy.Lanes.SecurityAudit): exit 0 when the
      # lock has any package version change (majors included); also
      # unlock-neighbors, lock-version and reaches:
      elixir .github/scripts/security_lane.exs bump <old mix.lock> <new mix.lock>

      # The JSON report out of `mix deps.audit --format json` output that may
      # also hold compile output (exit 3 when there is none):
      elixir .github/scripts/security_lane.exs extract-json audit.out

  `pr.json` is `gh pr view --json title,body,labels` (labels as `[{"name": …}]`).
  JSON is read with a small parser here, so no deps are needed.

  In `main` mode one more rule applies: everything production would get (the
  files changed since `--production`) is a lock-only bump of existing hex
  packages (majors included) or on the `[admin]` list. Added or removed
  packages, and git or other refs, wait for a founder OK.

  The lane goes to `$GITHUB_OUTPUT` (`lane=security|normal` and
  `advisories=<ids>`), the rules with their results to `$GITHUB_STEP_SUMMARY`,
  and both to stdout.
  """

  alias TalesForge.Ops.Deploy.Lanes
  alias TalesForge.Ops.Deploy.Lanes.Security
  alias TalesForge.Ops.Deploy.Lanes.Shell

  defmodule Run do
    @moduledoc """
    One lane decision: the pull request (`pr.json` decoded), whether CI is
    green, the git runner and, in `main` mode, the deploy lanes.
    """
    defstruct [:pr, :git, :lanes, ci_green: false]

    @typedoc "One lane decision's inputs."
    @type t :: %__MODULE__{
            pr: map(),
            git: ([String.t()] -> {String.t(), non_neg_integer()}),
            lanes: TalesForge.Ops.Deploy.Lanes.t() | nil,
            ci_green: boolean()
          }
  end

  @typedoc "Runs a git command (argument list) and returns `{output, exit_status}`."
  @type git :: ([String.t()] -> {String.t(), non_neg_integer()})

  @typedoc "The decision, ready to print."
  @type result :: %{lane: :security | :normal, advisories: [String.t()], summary: [String.t()]}

  @doc "Entry point for the script."
  @spec main([String.t()]) :: :ok
  def main([mode | argv]) when mode in ["pr", "main"] do
    {opts, _rest, _invalid} =
      OptionParser.parse(argv,
        strict: [
          base: :string,
          head: :string,
          sha: :string,
          production: :string,
          pr: :string,
          ci: :string,
          lanes: :string
        ]
      )

    run = %Run{
      pr: opts[:pr] |> File.read!() |> decode_pr(),
      ci_green: opts[:ci] == "success",
      git: &Shell.git/1
    }

    emit(decide(mode, run, opts))
  end

  def main(["extract-json", path]) do
    case extract_json(File.read!(path)) do
      {:ok, json} ->
        IO.write(json)

      :error ->
        IO.puts(:stderr, "no JSON object with \"vulnerabilities\" found in #{path}")
        System.halt(3)
    end
  end

  def main(_argv) do
    IO.puts(
      :stderr,
      "usage: security_lane.exs pr|main [options] (see TalesForge.Ops.Deploy.Lanes.SecurityCLI)"
    )

    System.halt(2)
  end

  defp decide("pr", run, opts), do: decide_pr(run, opts[:base], opts[:head])

  defp decide("main", run, opts) do
    lanes = Lanes.load(opts[:lanes] || Lanes.default_path())
    decide_main(%{run | lanes: lanes}, opts[:sha], Shell.blank_to_nil(opts[:production]))
  end

  @doc "The lane of a pull request: its changes from the merge base of `base` and `head` to `head`."
  @spec decide_pr(Run.t(), String.t(), String.t()) :: result()
  def decide_pr(%Run{git: git} = run, base, head) do
    {merge_base, _} = git.(["merge-base", base, head])
    from = String.trim(merge_base)
    result = Security.check(input(run, from, head))
    render(result, "pull request (`#{short(from)}`..`#{short(head)}`)", run.pr)
  end

  @doc """
  The lane of merge `sha` on main: the merge against its first parent, plus
  everything since the commit production runs (`nil` when unknown). The run
  needs its `lanes`.
  """
  @spec decide_main(Run.t(), String.t(), String.t() | nil) :: result()
  def decide_main(%Run{} = run, sha, production) do
    merge = Security.check(input(run, "#{sha}^1", sha))
    since = since_production(run, sha, production)
    lane = if since.ok, do: merge.lane, else: :normal
    render(%{merge | rules: merge.rules ++ [since], lane: lane}, "merge `#{short(sha)}`", run.pr)
  end

  @doc false
  @spec since_production(Run.t(), String.t(), String.t() | nil) :: Security.rule()
  def since_production(_run, _sha, nil),
    do: since_rule(false, "The commit production runs is unknown (no `deployed/production` tag).")

  def since_production(%Run{git: git} = run, sha, production) do
    cond do
      production == sha ->
        since_rule(false, "Production already runs `#{short(sha)}`.")

      elem(git.(["merge-base", "--is-ancestor", production, sha]), 1) != 0 ->
        since_rule(
          false,
          "Production runs `#{short(production)}`, which is not an ancestor of this merge."
        )

      true ->
        since_changes(run, production, sha)
    end
  end

  # Production is behind and an ancestor: what it would get on top.
  defp since_changes(%Run{git: git, lanes: lanes}, production, sha) do
    files = changed_files(git, production, sha)
    others = Enum.reject(files, &(&1 in ["mix.lock", "mix.exs"] or Lanes.admin?(lanes, &1)))

    cond do
      others != [] ->
        others_rule(others)

      "mix.exs" in files and not pins_only?(git, production, sha) ->
        since_rule(false, "Since production, `mix.exs` changes more than version requirements.")

      true ->
        lock_rule(lock_changes(git, production, sha), production)
    end
  end

  defp others_rule(others),
    do:
      since_rule(
        false,
        "Production would also get changes that wait for a founder OK: " <>
          Enum.map_join(Enum.take(others, 20), ", ", &"`#{&1}`") <> "."
      )

  defp lock_rule(:error, _production),
    do: since_rule(false, "Since production, `mix.lock` could not be parsed.")

  defp lock_rule(changes, production) do
    case Enum.reject(changes, &Security.existing_hex_change?/1) do
      [] ->
        since_rule(
          true,
          "Since `#{short(production)}`: only lock bumps and admin files."
        )

      bad ->
        since_rule(
          false,
          "Since production, a package was added, removed, or is not hex: " <>
            Security.describe_changes(bad)
        )
    end
  end

  defp pins_only?(git, from, to),
    do:
      Security.only_version_pins?(
        show(git, from, "mix.exs") || "",
        show(git, to, "mix.exs") || ""
      )

  defp lock_changes(git, from, to) do
    Security.lock_changes(show(git, from, "mix.lock") || "", show(git, to, "mix.lock") || "")
  rescue
    ArgumentError -> :error
  end

  defp since_rule(ok, detail), do: %{name: "Production gets nothing else", ok: ok, detail: detail}

  defp input(%Run{pr: pr, git: git} = run, from, to) do
    %{
      files: changed_files(git, from, to),
      old_lock: show(git, from, "mix.lock"),
      new_lock: show(git, to, "mix.lock"),
      old_mix_exs: show(git, from, "mix.exs"),
      new_mix_exs: show(git, to, "mix.exs"),
      title: pr["title"] || "",
      body: pr["body"] || "",
      labels: Enum.map(pr["labels"] || [], &(&1["name"] || "")),
      ci_green: run.ci_green
    }
  end

  defp render(result, what, pr) do
    advisories = Security.advisory_ids((pr["title"] || "") <> "\n" <> (pr["body"] || ""))

    heading =
      case result.lane do
        :security -> "### Security lane: yes"
        :normal -> "### Security lane: no, normal lane"
      end

    rules =
      Enum.map(result.rules, fn r ->
        "- #{if r.ok, do: "PASS", else: "FAIL"} **#{r.name}:** #{r.detail}"
      end)

    outcome =
      case result.lane do
        :security ->
          [
            "",
            "All rules pass for the #{what}: it ships through playtest, the smoke check and production without a founder OK."
          ]

        :normal ->
          [
            "",
            "The #{what} takes the normal lane: playtest, then production after a founder's Approve."
          ]
      end

    %{
      lane: result.lane,
      advisories: advisories,
      summary: [heading, "" | rules] ++ outcome
    }
  end

  defp changed_files(git, from, to) do
    case git.(["diff", "--name-only", "--no-renames", from, to]) do
      {out, 0} -> String.split(out, "\n", trim: true)
      {out, status} -> raise "git diff #{from} #{to} failed (#{status}): #{out}"
    end
  end

  defp show(git, rev, path) do
    case git.(["show", "#{rev}:#{path}"]) do
      {out, 0} -> out
      _ -> nil
    end
  end

  defp emit(%{lane: lane, advisories: advisories, summary: summary}) do
    markdown = Enum.join(summary, "\n") <> "\n"
    IO.puts(markdown)
    Shell.append_env("GITHUB_OUTPUT", "lane=#{lane}\nadvisories=#{Enum.join(advisories, " ")}\n")
    Shell.append_env("GITHUB_STEP_SUMMARY", markdown)
  end

  @doc """
  Reads the `gh pr view --json title,body,labels` output. A small JSON reader
  (objects, arrays, strings, numbers, booleans, null), so the script runs
  without deps.

      iex> TalesForge.Ops.Deploy.Lanes.SecurityCLI.decode_pr(~s({"title":"security: x","labels":[{"name":"security"}]}))
      %{"labels" => [%{"name" => "security"}], "title" => "security: x"}
  """
  @spec decode_pr(String.t()) :: map()
  def decode_pr(json) do
    case value(skip(json)) do
      {map, rest} when is_map(map) ->
        if skip(rest) == "", do: map, else: raise(ArgumentError, "trailing data after JSON")

      _ ->
        raise ArgumentError, "expected a JSON object"
    end
  end

  @doc """
  The `mix deps.audit --format json` report out of `output`: the last JSON
  object with a `"vulnerabilities"` key, as the original text. Other text
  around it (compile warnings) is skipped. `:error` when there is none.

      iex> TalesForge.Ops.Deploy.Lanes.SecurityCLI.extract_json(~s(warning: x {y} {"pass":true,"vulnerabilities":[]}))
      {:ok, ~s({"pass":true,"vulnerabilities":[]})}
      iex> TalesForge.Ops.Deploy.Lanes.SecurityCLI.extract_json("warning: no report")
      :error
  """
  @spec extract_json(String.t()) :: {:ok, String.t()} | :error
  def extract_json(output) do
    ~r/\{/
    |> Regex.scan(output, return: :index)
    |> Enum.map(fn [{start, _}] -> report_at(output, start) end)
    |> Enum.reject(&is_nil/1)
    |> List.last()
    |> case do
      nil -> :error
      json -> {:ok, json}
    end
  end

  defp report_at(output, start) do
    text = binary_part(output, start, byte_size(output) - start)

    case value(text) do
      {%{"vulnerabilities" => list}, rest} when is_list(list) ->
        binary_part(text, 0, byte_size(text) - byte_size(rest))

      _ ->
        nil
    end
  rescue
    _ -> nil
  end

  defp skip(<<c, rest::binary>>) when c in ~c" \t\r\n", do: skip(rest)
  defp skip(rest), do: rest

  defp value("{" <> rest), do: object(skip(rest), %{})
  defp value("[" <> rest), do: array(skip(rest), [])
  defp value("\"" <> rest), do: string(rest, [])
  defp value("true" <> rest), do: {true, rest}
  defp value("false" <> rest), do: {false, rest}
  defp value("null" <> rest), do: {nil, rest}

  defp value(text) do
    case Regex.run(~r/\A-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?/, text) do
      [num] ->
        {parse_number(num), binary_part(text, byte_size(num), byte_size(text) - byte_size(num))}

      _ ->
        raise ArgumentError, "invalid JSON"
    end
  end

  defp parse_number(num) do
    case Integer.parse(num) do
      {int, ""} -> int
      _ -> String.to_float(num)
    end
  end

  defp object("}" <> rest, acc), do: {acc, rest}

  defp object("\"" <> text, acc) do
    {key, after_key} = string(text, [])
    ":" <> after_colon = skip(after_key)
    {val, after_value} = value(skip(after_colon))
    acc = Map.put(acc, key, val)

    case skip(after_value) do
      "," <> rest -> object(skip(rest), acc)
      "}" <> rest -> {acc, rest}
    end
  end

  defp array("]" <> rest, acc), do: {Enum.reverse(acc), rest}

  defp array(text, acc) do
    {val, rest} = value(text)

    case skip(rest) do
      "," <> rest -> array(skip(rest), [val | acc])
      "]" <> rest -> {Enum.reverse([val | acc]), rest}
    end
  end

  defp string("\"" <> rest, acc), do: {acc |> Enum.reverse() |> IO.iodata_to_binary(), rest}

  defp string("\\u" <> <<hex::binary-size(4), rest::binary>>, acc) do
    code = String.to_integer(hex, 16)

    {char, rest} =
      if code in 0xD800..0xDBFF do
        "\\u" <> <<low::binary-size(4), rest::binary>> = rest
        {0x10000 + (code - 0xD800) * 0x400 + (String.to_integer(low, 16) - 0xDC00), rest}
      else
        {code, rest}
      end

    string(rest, [<<char::utf8>> | acc])
  end

  defp string("\\" <> <<c, rest::binary>>, acc) do
    char =
      case c do
        ?n -> "\n"
        ?t -> "\t"
        ?r -> "\r"
        ?b -> "\b"
        ?f -> "\f"
        other -> <<other>>
      end

    string(rest, [char | acc])
  end

  defp string(<<c::utf8, rest::binary>>, acc), do: string(rest, [<<c::utf8>> | acc])

  defp short(nil), do: "unknown"
  defp short(sha), do: String.slice(sha, 0, 7)
end

defmodule TalesForge.Ops.Deploy.Lanes.SecurityFix do
  @moduledoc """
  The **security-fix** lane (`docs/environments.md`, "Off-hours security fixes";
  Fredrik, 2026-10-27 and 2026-11-23): outside working hours a bot may merge a
  pull request that fixes a high or critical dependency advisory. After the
  playtest smoke check succeeds, the deploy proceeds without a founder's
  approval, at any hour, through the `production-security` environment. A flaw
  in our own code gets containment only, never this lane.

  `check/1` is the guard. It runs twice, each time from `main`'s copy of this
  module (never the pull request's): before the merge (`stage: :merge`,
  `security-lane.yml`) and again right before the deploy (`stage: :deploy`,
  `security-fix-deploy.yml`), where the diff is production's sha against the
  sha to ship. Every rule must pass:

    1. **Main only.** The run is on `refs/heads/main`; a deploy ships the tip
       of `main`.
    2. **Merge only: outside working hours.** Not Mon-Fri 08:00-18:00
       Europe/Stockholm. A deploy may run at any hour (Fredrik, 2026-11-23).
    3. **CI green** (Test and Dialyzer) on the exact sha.
    4. **Size cap.** At most 10 files and 300 changed lines.
    5. **No founder paths** from `.github/deploy-lanes.txt`, except `mix.exs`
       and `mix.lock`.
    6. **Advisory.** A package that changes in `mix.lock` has a hex.pm advisory
       at its base version, rated high or critical, that is gone at its head
       version, and whose OSV record names that Hex package with the same CVSS
       vector and is not withdrawn. An unknown head audit is not clean.
    7. Merge: the label `security-fix`. Deploy: every merge since production
       is a `security-fix` pull request.

  The defaults of `Input` fail every rule. Standard library only, so the
  workflows load it with plain `elixir` (`.github/scripts/security_fix.exs`).

      iex> TalesForge.Ops.Deploy.Lanes.SecurityFix.working_hours?({5, 17})
      true
      iex> TalesForge.Ops.Deploy.Lanes.SecurityFix.working_hours?({6, 12})
      false
  """

  alias TalesForge.Ops.Deploy.Lanes

  @max_files 10
  @max_lines 300
  @label "security-fix"
  @allowed ["mix.exs", "mix.lock"]

  defmodule Input do
    @moduledoc "What the edge gathered for `TalesForge.Ops.Deploy.Lanes.SecurityFix.check/1`."

    @typedoc """
    `clock` is `{iso_weekday, hour}` in Europe/Stockholm. `audit` maps
    `{package, version}` to hex.pm's `security_advisories`; `osv` maps an
    advisory id to its OSV record. `merges` holds `%{"sha", "labels"}` per
    merge since production.
    """
    @type t :: %__MODULE__{
            stage: :merge | :deploy,
            ref: String.t(),
            sha: String.t(),
            main_sha: String.t(),
            clock: {1..7, 0..23},
            ci_green: boolean(),
            lanes: Lanes.t() | nil,
            numstat: String.t(),
            changes: [map()],
            audit: %{{String.t(), String.t()} => [map()]},
            osv: %{String.t() => map()},
            labels: [String.t()],
            merges: [map()]
          }
    defstruct stage: :deploy,
              ref: "",
              sha: "",
              main_sha: "",
              clock: {1, 12},
              ci_green: false,
              lanes: nil,
              numstat: "",
              changes: [],
              audit: %{},
              osv: %{},
              labels: [],
              merges: []
  end

  @type rule :: %{name: String.t(), ok: boolean(), detail: String.t()}
  @type result :: %{ok: boolean(), rules: [rule()], advisories: [String.t()]}

  @doc "Checks every rule; `ok` only when all pass."
  @spec check(Input.t()) :: result()
  def check(%Input{} = input) do
    ids = fixed_advisories(input)
    files = parse_numstat(input.numstat)

    rules =
      [
        main_rule(input),
        rule("CI green on the sha", input.ci_green, ci_detail(input.ci_green)),
        size_rule(files),
        founder_rule(input.lanes, files),
        rule(
          "A high or critical OSV advisory on base is gone on head",
          ids != [],
          list(ids)
        )
      ] ++ stage_rules(input)

    %{ok: Enum.all?(rules, & &1.ok), rules: rules, advisories: ids}
  end

  @doc "Mon-Fri 08:00-17:59 (`{iso_weekday, hour}`)."
  @spec working_hours?({integer(), integer()}) :: boolean()
  def working_hours?({day, hour}), do: day in 1..5 and hour in 8..17

  @doc "One Markdown line per rule."
  @spec summary(result()) :: [String.t()]
  def summary(%{rules: rules}) do
    for r <- rules, do: "- #{if r.ok, do: "PASS", else: "FAIL"} #{r.name}: #{r.detail}"
  end

  defp main_rule(%Input{stage: :merge, ref: ref}),
    do: rule("Main only", ref == "refs/heads/main", ref)

  defp main_rule(%Input{ref: ref, sha: sha, main_sha: main}) do
    ok = ref == "refs/heads/main" and sha != "" and sha == main
    rule("Main only", ok, "#{ref}, #{sha} (tip of main #{main})")
  end

  defp stage_rules(%Input{stage: :merge, labels: labels, clock: clock}) do
    [
      rule("Outside working hours", not working_hours?(clock), "#{inspect(clock)}"),
      rule("Label #{@label}", @label in labels, list(labels))
    ]
  end

  defp stage_rules(input) do
    shas = for m <- input.merges, @label not in m["labels"], do: m["sha"]

    [
      rule(
        "Only #{@label} merges since production",
        input.merges != [] and shas == [],
        "not #{@label}: #{list(shas)}"
      )
    ]
  end

  defp ci_detail(true), do: "Test and Dialyzer passed."
  defp ci_detail(false), do: "Test or Dialyzer did not pass."

  defp size_rule(files) do
    lines = files |> Enum.map(&elem(&1, 1)) |> Enum.sum()
    ok = files != [] and length(files) <= @max_files and lines <= @max_lines

    rule(
      "At most #{@max_files} files and #{@max_lines} lines",
      ok,
      "#{length(files)} files, #{lines} lines"
    )
  end

  defp founder_rule(nil, _files),
    do: rule("No founder paths", false, "deploy-lanes.txt not loaded")

  defp founder_rule(lanes, files) do
    bad =
      for {path, _} <- files, path not in @allowed, Lanes.founder?(lanes, path), do: path

    rule("No founder paths", bad == [], list(bad))
  end

  defp parse_numstat(numstat) do
    for line <- String.split(numstat, "\n", trim: true),
        [added, deleted, path] <- [String.split(line, "\t", parts: 3)],
        do: {path, count(added) + count(deleted)}
  end

  defp count("-"), do: 0
  defp count(n), do: String.to_integer(n)

  defp fixed_advisories(%Input{changes: changes} = input),
    do: changes |> Enum.flat_map(&fixed_by(input, &1)) |> Enum.uniq()

  defp fixed_by(%Input{audit: audit, osv: osv}, change) do
    case head_audit(audit, change) do
      {:ok, head} ->
        gone = Enum.map(head, & &1["id"])

        for advisory <- Map.get(audit, {change.package, change.from}, []),
            advisory["id"] not in gone,
            qualifies?(advisory, osv[advisory["id"]], change.package),
            do: advisory["id"]

      :error ->
        []
    end
  end

  defp qualifies?(advisory, record, package),
    do: severe?(advisory) and osv_confirms?(record, package, advisory["cvss_vector"])

  defp head_audit(_audit, %{to: nil}), do: {:ok, []}
  defp head_audit(audit, change), do: Map.fetch(audit, {change.package, change.to})

  defp severe?(advisory),
    do: advisory["withdrawn_at"] == nil and advisory["cvss_rating"] in ["high", "critical"]

  defp osv_confirms?(%{"affected" => affected} = record, package, vector) do
    names = for %{"package" => %{"ecosystem" => "Hex", "name" => name}} <- affected, do: name
    vectors = for %{"score" => score} <- record["severity"] || [], do: score
    record["withdrawn"] == nil and package in names and vector in vectors
  end

  defp osv_confirms?(_record, _package, _vector), do: false

  defp list([]), do: "none"
  defp list(items), do: Enum.join(items, ", ")

  defp rule(name, ok, detail), do: %{name: name, ok: ok, detail: detail}
end

defmodule TalesForge.Ops.Deploy.Lanes.HexAudit do
  @moduledoc """
  Reads the advisories out of `mix hex.audit` output, for
  `.github/workflows/security-audit.yml` (through
  `.github/scripts/hex_audit.exs`, plain `elixir`, no deps).

  `mix hex.audit` knows the Hex advisories (EEF CNA, osv.dev) before
  `mix deps.audit` does: on 2026-10-26 CI's hex.audit failed on jose
  (run 40395854829) while the audit's deps.audit reported nothing, so the
  jose and bandit bumps (#582, #585) were opened by hand. The report has
  the `mix deps.audit --format json` shape, so these advisories go into the
  same bump loop.

      elixir .github/scripts/hex_audit.exs hex-audit.out hex-audit.err

  prints `{"vulnerabilities": [...]}` (an empty list when there is none).
  """

  defmodule Advisory do
    @moduledoc "One advisory line of `mix hex.audit`, with its title and link."
    defstruct package: "", version: "", id: "", severity: "", title: "", url: ""

    @typedoc "One advisory on one package version."
    @type t :: %__MODULE__{
            package: String.t(),
            version: String.t(),
            id: String.t(),
            severity: String.t(),
            title: String.t(),
            url: String.t()
          }
  end

  # "  jose 1.11.12 - EEF-CVE-2026-65625 (MEDIUM)"
  @header ~r/^(\S+) (\S+) - (\S+) \((\w+)\)$/
  # Lines between a header and its title that are not the title. Hex prints
  # "Found packages …" to stderr, so it can land anywhere in the report.
  @not_title ["", "Advisories:", "Found packages with security advisories"]

  @doc """
  The advisories in `mix hex.audit` output (stdout and stderr together), in
  report order.

      iex> TalesForge.Ops.Deploy.Lanes.HexAudit.advisories("  plug 1.14.0 - GHSA-aaaa-bbbb-cccc (HIGH)\\n    Bad\\n")
      [%TalesForge.Ops.Deploy.Lanes.HexAudit.Advisory{package: "plug", version: "1.14.0",
        id: "GHSA-aaaa-bbbb-cccc", severity: "high", title: "Bad"}]
  """
  @spec advisories(String.t()) :: [Advisory.t()]
  def advisories(output) do
    output
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.reduce([], &add_line/2)
    |> Enum.reverse()
  end

  defp add_line(line, acc) do
    case Regex.run(@header, line, capture: :all_but_first) do
      [package, version, id, severity] ->
        advisory = %Advisory{package: package, version: version, id: id}
        [%{advisory | severity: String.downcase(severity)} | acc]

      nil ->
        detail(line, acc)
    end
  end

  defp detail(_line, []), do: []
  defp detail("http" <> _ = url, [advisory | rest]), do: [%{advisory | url: url} | rest]
  defp detail("aka:" <> _, acc), do: acc
  defp detail(line, acc) when line in @not_title, do: acc

  defp detail(line, [%Advisory{title: ""} = advisory | rest]),
    do: [%{advisory | title: line} | rest]

  defp detail(_line, acc), do: acc

  @doc "The advisories as a `mix deps.audit --format json` report."
  @spec report([Advisory.t()]) :: map()
  def report(advisories), do: %{"vulnerabilities" => Enum.map(advisories, &vulnerability/1)}

  defp vulnerability(%Advisory{} = a) do
    %{
      "dependency" => %{"package" => a.package, "version" => a.version},
      "advisory" => %{
        "id" => a.id,
        "severity" => a.severity,
        "title" => a.title,
        "url" => a.url,
        "first_patched_versions" => []
      }
    }
  end

  @doc "Entry point for the script: reads the output files, prints the JSON report."
  @spec main([Path.t()]) :: :ok
  def main(paths) do
    paths
    |> Enum.map_join("\n", &File.read!/1)
    |> advisories()
    |> report()
    |> JSON.encode!()
    |> IO.puts()
  end
end
