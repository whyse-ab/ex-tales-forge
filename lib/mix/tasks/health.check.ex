defmodule Mix.Tasks.Health.Check do
  @shortdoc "Fails when code health gets worse than at the base commit"
  @moduledoc """
  The code health ratchet. Measures today's numbers and compares them with
  the same numbers measured at the base commit (`--base REF`, default
  `origin/main`): it checks the base out in a temporary git worktree and
  runs `mix health.check --out FILE` there. No baseline is committed, so
  PRs never conflict on one: the base's own debt is the allow-list. The
  build fails when:

    * an xref cycle count goes up, or a cycle appears that does not fit in
      the baseline tangle it overlaps (a new or a bigger cycle). The tangle
      is the union of the baseline cycles that share files with each other.
      `mix xref graph --format cycles` lists only some of the cycles, so
      cutting one path can bring an older path between the same files into
      the list; that is not a new cycle. A compile-connected cycle is also
      compared with the tangles of all cycles, because every
      compile-connected cycle is a cycle. The `all` cycles leave out
      `lib/ex_tales_forge_web/router.ex`: every LiveView links to the router
      with `~p` and the router names every LiveView, so each page would be
      in a cycle with every other. The compile-connected cycles keep the
      router. Neither counts a cycle through an Ecto association edge
      between schemas (`belongs_to`, `has_many`, …; see
      `Mix.Tasks.Health.Check.Schemas`): a parent's `has_many` and its
      child's `belongs_to` are the framework idiom, not a tangle;
    * a LiveView gets a new xref reference to another LiveView
      (`live_view_references`, `Mix.Tasks.Health.Check.LiveViews`);
    * a file in `lib/ex_tales_forge/` gets a new xref reference to a file in
      `lib/ex_tales_forge_web/` that is not in the baseline. The edges from
      `lib/ex_tales_forge/application.ex` to the web children it starts
      (endpoint, telemetry, presence) do not count: Phoenix generates that
      supervision tree;
    * a function goes over the Credo cyclomatic complexity (#{9}) or ABC size
      (#{30}) limit and is not in the baseline, or a baseline function scores
      higher than its baseline value (its ceiling);
    * a function head has #{4} or more parameters and is not in the baseline
      (`wide_functions`, `Mix.Tasks.Health.Check.Params`), or a listed
      function gains parameters;
    * a public function lacks a `@spec` and is not in the baseline
      (`undocumented_functions`, `Mix.Tasks.Health.Check.Specs`);
    * a `lib/` file has more untestable prose lines than at the base, or a
      new `lib/` file has any (`untestable_prose`,
      `Mix.Tasks.Health.Check.Prose`);
    * the touched `lib/` files that exist at the base do not score at least
      1 lower in total Credo ABC size, or one of them scores more than 10%
      (and more than 3) above its base score (`Mix.Tasks.Health.Check.Files`). New files are
      left out of that net and only keep to the limits above;
    * a changed `test/` file becomes `async: false` without a
      `# async: false - <reason>` comment, or has more `Process.sleep`
      calls than at the base (`Mix.Tasks.Health.Check.Tests`).

  "The baseline" below is the base's numbers, with the function names of
  moved modules renamed (`Mix.Tasks.Health.Check.Renames`, a temporary
  list). A raised Credo limit also fails. CI passes the merge's first parent as the base (the PR's base
  branch, or on a push to main the commit before the merge).

      mix health.check                  # against origin/main
      mix health.check --base HEAD^1
      mix health.check --out FILE       # only write today's numbers as JSON
  """
  use Mix.Task

  alias Mix.Tasks.Health.Check.{Files, LiveViews, Params, Prose, Renames, Schemas, Specs, Tests}

  # The committed baseline that bases from before the base run still carry.
  @old_baseline "docs/health/baseline.json"
  @limits %{"cyclomatic_complexity" => 9, "abc_size" => 30}
  @domain "lib/ex_tales_forge/"
  @web "lib/ex_tales_forge_web/"
  @router "lib/ex_tales_forge_web/router.ex"
  @labels %{
    "all" => ["--exclude", @router],
    "compile-connected" => ["--label", "compile-connected"]
  }
  # The version of how the numbers are counted, kept in each history row so
  # the chart marks a drop that comes from counting, not refactoring.
  # 2: the `all` cycles leave out the router.
  # 3: domain -> web references leave out application.ex's web children.
  # 4: the cycles leave out Ecto association edges between schemas
  #    (`Mix.Tasks.Health.Check.Schemas`).
  @counting 4
  @application "lib/ex_tales_forge/application.ex"
  @supervised ~w(lib/ex_tales_forge_web/endpoint.ex lib/ex_tales_forge_web/telemetry.ex
                 lib/ex_tales_forge_web/presence.ex)

  @impl Mix.Task
  def run(args) do
    {opts, _} = OptionParser.parse!(args, strict: [base: :string, out: :string])

    if out = opts[:out] do
      File.write!(out, Jason.encode!(collect()))
    else
      ref = opts[:base] || "origin/main"
      base = base_numbers(ref)
      current = collect()

      report(
        check(base, current) ++
          Prose.errors(base, current, Prose.new_files(ref)) ++
          limit_errors(base, @limits) ++ Files.check(ref) ++ Tests.check(ref),
        ref
      )
    end
  end

  defp report([], ref), do: Mix.shell().info("Code health: no worse than #{ref}.")

  defp report(errors, ref) do
    Enum.each(errors, &Mix.shell().error/1)
    Mix.raise("Code health got worse than #{ref} (#{length(errors)} problems).")
  end

  defp base_numbers(ref) do
    case git(["show", "#{ref}:#{@old_baseline}"]) do
      {json, 0} -> Jason.decode!(json)
      {_, _} -> measure(ref)
    end
  end

  # Measures `ref` in a temporary worktree with its own `mix health.check`.
  # It reuses this checkout's build, and its deps when `mix.lock` is the same.
  defp measure(ref) do
    dir =
      Path.join(
        System.tmp_dir!(),
        "health-base-#{System.unique_integer([:positive])}"
      )

    out = dir <> ".json"
    {_, 0} = git(["worktree", "add", "--detach", "--quiet", dir, ref])

    try do
      File.mkdir_p!(Path.join(dir, "_build"))
      {_, 0} = System.cmd("cp", ["-a", Mix.Project.build_path(), Path.join(dir, "_build")])
      tasks = if share_deps(dir), do: [], else: ["deps.get", "+"]
      env = [{"MIX_ENV", to_string(Mix.env())}]
      args = ["do"] ++ tasks ++ ["compile", "+", "health.check", "--out", out]

      case System.cmd("mix", args, cd: dir, env: env, stderr_to_stdout: true) do
        {_, 0} -> out |> File.read!() |> Jason.decode!()
        {log, _} -> Mix.raise("Could not measure #{ref}:\n" <> log)
      end
    after
      git(["worktree", "remove", "--force", dir])
      File.rm(out)
    end
  end

  defp share_deps(dir) do
    same = File.read(Path.join(dir, "mix.lock")) == File.read("mix.lock")
    if same, do: File.ln_s!(Path.expand(Mix.Project.deps_path()), Path.join(dir, "deps"))
    same
  end

  defp git(args), do: System.cmd("git", args, stderr_to_stdout: true)

  @doc "Today's numbers, what `--out` writes."
  @spec collect() :: map()
  def collect do
    assoc = Schemas.edges()
    cycles = Map.new(@labels, fn {name, args} -> {name, cycles(args, assoc)} end)
    plain = mix(["xref", "graph", "--format", "plain"])

    numbers = %{
      "date" => Date.to_iso8601(Date.utc_today()),
      "counting" => @counting,
      "limits" => @limits,
      "cycles" => cycles,
      "web_references" => parse_web_references(plain),
      "live_view_references" => LiveViews.references(LiveViews.files(), edges(plain)),
      "complex_functions" => complex_functions(),
      "wide_functions" => Params.collect(),
      "undocumented_functions" => Specs.collect(),
      "untestable_prose" => Prose.collect()
    }

    Map.put(numbers, "summary", summary(numbers))
  end

  defp summary(numbers) do
    cycles = numbers["cycles"]
    refs = numbers["web_references"]

    %{
      "cycle_count" => Map.new(cycles, fn {k, v} -> {k, length(v)} end),
      "largest_cycle" => Map.new(cycles, fn {k, v} -> {k, max_size(v)} end),
      "web_reference_files" => length(refs),
      "web_reference_edges" => edge_count(refs),
      "live_view_reference_edges" => edge_count(numbers["live_view_references"]),
      "complex_function_count" => length(numbers["complex_functions"]),
      "wide_function_count" => length(numbers["wide_functions"])
    }
  end

  defp edge_count(refs), do: refs |> Enum.flat_map(& &1["to"]) |> length()

  defp max_size([]), do: 0
  defp max_size(cycles), do: cycles |> Enum.map(& &1["size"]) |> Enum.max()

  defp mix(args) do
    {out, _status} = System.cmd("mix", args)
    out
  end

  @doc """
  Parses `mix xref graph --format cycles` output. A cycle with an edge in
  `assoc` (`Mix.Tasks.Health.Check.Schemas.edges/1`) does not count.
  """
  @spec parse_cycles(String.t()) :: [map()]
  def parse_cycles(out, assoc \\ MapSet.new()) do
    out
    |> String.split(~r/^Cycle of length \d+:$/m)
    |> Enum.drop(1)
    |> Enum.map(&(Regex.scan(~r/^\s*(lib\/\S+)/m, &1, capture: :all_but_first) |> List.flatten()))
    |> Enum.reject(&Schemas.exempt?(&1, assoc))
    |> Enum.map(&%{"size" => length(&1), "members" => Enum.sort(&1)})
    |> Enum.sort_by(&{-&1["size"], &1["members"]})
  end

  defp cycles(args, assoc),
    do: parse_cycles(mix(["xref", "graph", "--format", "cycles"] ++ args), assoc)

  @doc "Parses `mix xref graph --format plain` into domain -> web file references."
  @spec parse_web_references(String.t()) :: [map()]
  def parse_web_references(out) do
    out
    |> edges()
    |> Enum.filter(&web_reference?/1)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.map(fn {from, to} -> %{"from" => from, "to" => Enum.sort(Enum.uniq(to))} end)
    |> Enum.sort_by(& &1["from"])
  end

  defp web_reference?({@application, sink}) when sink in @supervised, do: false

  defp web_reference?({source, sink}),
    do: String.starts_with?(source, @domain) and String.starts_with?(sink, @web)

  @doc "Every `{source, sink}` file reference in `mix xref graph --format plain` output."
  @spec edges(String.t()) :: [{String.t(), String.t()}]
  def edges(out) do
    out
    |> String.split("\n")
    |> Enum.flat_map_reduce(nil, fn line, source ->
      case Regex.run(~r/^[|`]-- (\S+)/, line) do
        [_, sink] -> {[{source, sink}], source}
        nil -> {[], String.trim(line)}
      end
    end)
    |> elem(0)
  end

  defp complex_functions do
    Files.credo([
      {Credo.Check.Refactor.CyclomaticComplexity,
       [max_complexity: @limits["cyclomatic_complexity"]]},
      {Credo.Check.Refactor.ABCSize, [max_size: @limits["abc_size"]]}
    ])
    |> parse_credo()
  end

  @doc "Turns Credo complexity issues into one entry per function with its scores."
  @spec parse_credo([map()]) :: [map()]
  def parse_credo(issues) do
    issues
    |> Enum.group_by(& &1["scope"])
    |> Enum.map(fn {scope, issues} ->
      Enum.reduce(issues, %{"function" => scope, "file" => hd(issues)["filename"]}, &add_score/2)
    end)
    |> Enum.sort_by(& &1["function"])
  end

  defp add_score(issue, acc) do
    key = if issue["check"] =~ "ABCSize", do: "abc_size", else: "cyclomatic_complexity"
    score = Files.score(issue)
    Map.update(acc, key, score, &max(&1, score))
  end

  @doc "Problems in `current` compared with `baseline` (empty when no worse)."
  @spec check(map(), map()) :: [String.t()]
  def check(baseline, current) do
    baseline = Renames.apply(baseline)

    cycle_errors(baseline, current) ++
      reference_errors(baseline, current) ++
      function_errors(baseline, current) ++
      wide_errors(baseline, current) ++ Specs.errors(baseline, current)
  end

  @doc "A Credo limit in `limits` that is higher than at the base."
  @spec limit_errors(map(), map()) :: [String.t()]
  def limit_errors(base, limits) do
    for {k, v} <- limits, v > base["limits"][k], do: "limit #{k} raised to #{v}"
  end

  defp cycle_errors(baseline, current) do
    Enum.flat_map(current["cycles"], fn {label, cycles} ->
      old = Map.get(baseline["cycles"], label, [])

      count =
        if length(cycles) > length(old),
          do: ["#{label} cycles: #{length(cycles)}, baseline #{length(old)}"],
          else: []

      count ++
        for cycle <- cycles,
            not known_cycle?(cycle, old ++ Map.get(baseline["cycles"], "all", [])) do
          "#{label} cycle of #{cycle["size"]} is new or bigger: #{Enum.join(cycle["members"], ", ")}"
        end
    end)
  end

  # A cycle is known when its files fit in the baseline tangle it overlaps.
  defp known_cycle?(cycle, old) do
    members = MapSet.new(cycle["members"])
    old = Enum.map(old, &MapSet.new(&1["members"]))
    MapSet.subset?(members, tangle(members, MapSet.new(), old))
  end

  # The union of the baseline cycles that share files with `seen`, grown
  # until no other baseline cycle touches it.
  defp tangle(seen, acc, old) do
    case Enum.split_with(old, &(not MapSet.disjoint?(&1, seen))) do
      {[], _rest} ->
        acc

      {joined, rest} ->
        grown = Enum.reduce(joined, acc, &MapSet.union/2)
        tangle(grown, grown, rest)
    end
  end

  defp reference_errors(baseline, current) do
    new_references(baseline["web_references"], current["web_references"], "#{@domain} -> #{@web}") ++
      live_view_errors(baseline, current)
  end

  # A base from before the LiveView rule has no list: nothing to compare
  # with (the PR that adds the rule).
  defp live_view_errors(%{"live_view_references" => allowed}, current),
    do: new_references(allowed, current["live_view_references"], "LiveView -> LiveView")

  defp live_view_errors(_baseline, _current), do: []

  defp new_references(allowed, current, kind) do
    allowed = MapSet.new(pairs(allowed))

    for {from, to} = pair <- pairs(current), pair not in allowed do
      "new #{kind} reference: #{from} -> #{to}"
    end
  end

  defp pairs(refs), do: for(r <- refs, to <- r["to"], do: {r["from"], to})

  defp function_errors(baseline, current) do
    allowed = Map.new(baseline["complex_functions"], &{&1["function"], &1})

    Enum.flat_map(current["complex_functions"], fn fun ->
      ceiling_errors(fun, allowed[fun["function"]], baseline["limits"])
    end)
  end

  defp ceiling_errors(fun, nil, _limits),
    do: ["new function over the complexity limits: #{fun["function"]} (#{fun["file"]})"]

  defp ceiling_errors(fun, old, limits) do
    for {key, limit} <- limits, score = fun[key], score > (old[key] || limit) do
      "#{fun["function"]}: #{key} #{score}, ceiling #{old[key] || limit}"
    end
  end

  # A base from before the parameter rule has no list: nothing to compare
  # with (the PR that adds the rule). A listed function may lose
  # parameters (Mod.f/6 becomes Mod.f/5), not gain them.
  defp wide_errors(%{"wide_functions" => allowed}, current) do
    most =
      Enum.reduce(
        allowed,
        %{},
        &Map.update(&2, name_of(&1), &1["params"], fn n -> max(n, &1["params"]) end)
      )

    for fun <- current["wide_functions"],
        old = Map.get(most, name_of(fun), 0),
        fun["params"] > old do
      if old > 0,
        do: "#{fun["function"]}: gained parameters, now #{fun["params"]} (#{fun["file"]})",
        else: "new function with #{Params.min()}+ parameters: #{fun["function"]} (#{fun["file"]})"
    end
  end

  defp wide_errors(_baseline, _current), do: []

  defp name_of(fun), do: fun["function"] |> String.split("/") |> hd()
end
