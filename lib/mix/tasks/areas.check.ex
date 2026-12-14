defmodule Mix.Tasks.Areas.Check do
  @moduledoc """
  Fails on a new call from one code area into another area's internal modules
  (decision 0012, "a CI check stops calls into another area's internal
  modules").

      mix areas.check
      mix areas.check --base origin/main

  `.github/areas.txt` declares each area: its files, its public modules and
  its public data types. Code outside an area may name only those modules of
  the area. A file in no area is "unassigned": a call from it into an area's
  internals is a violation, and a call into it is not. The task compiles the
  project and reads the references that `mix xref graph` uses: the compile,
  export and runtime references of each file in the Mix compile manifest,
  with the module each reference names. Tests (`test/`) are not checked.
  `lib/mix/tasks/health.check.renames.ex` is not a caller, because it holds
  old and new module names as data.

  `.github/areas-allowlist.txt` holds the violations of today, one pair per
  line: `caller file -> internal module`, with an optional `# reason`. The
  check fails when:

    * a violation is not in the list. It prints the caller, the internal
      module, the area and the public module of the area;
    * a list entry is no longer a violation. Delete that entry, so the list
      only shrinks;
    * a pattern in `.github/areas.txt` matches no file;
    * with `--base REF`, the list has an entry that the list at REF does not
      have. A new entry needs Fredrik's OK in the PR. When REF has no list,
      this comparison is skipped. The list at REF is read with the module
      renames of `Mix.Tasks.Health.Check.Renames`, so a renamed module is
      not a new entry. It also reads the caller path of each base entry at
      its new path when the caller file moved: a file that is gone at the
      base path is found by the modules it defined, under their new names.
      So a moved caller file is not a new entry either (issue 897).
      A new entry is accepted when its target module was defined on REF in a
      file in no area: an existing call that is newly inside an area because
      its target moved (issue 897, decision 0023).

  CI runs it in the Test job.
  """

  use Mix.Task

  import Mix.Compilers.Elixir, only: [source: 2, module: 2]

  alias Mix.Tasks.Areas.Check.Moves
  alias Mix.Tasks.Health.Check.Renames
  alias TalesForge.Ops.Deploy
  alias TalesForge.Ops.Deploy.Lanes

  @shortdoc "Checks that areas call each other only through public modules"

  @areas_path ".github/areas.txt"
  @allowlist_path ".github/areas-allowlist.txt"
  @not_callers ["lib/mix/tasks/health.check.renames.ex"]

  @impl Mix.Task
  @spec run([String.t()]) :: :ok
  def run(args) do
    {opts, _, _} = OptionParser.parse(args, strict: [base: :string])

    Mix.Task.run("compile")
    areas = parse_areas(File.read!(@areas_path))
    references = references()
    allowlist = parse_allowlist(File.read!(@allowlist_path))
    {out, 0} = System.cmd("git", ["ls-files"])

    problems =
      problems(%{
        areas: areas,
        references: references,
        allowlist: allowlist,
        files: String.split(out, "\n", trim: true),
        base_allowlist: base_entries(opts[:base]),
        unassigned_on_base: Moves.unassigned_modules(opts[:base])
      })

    if Enum.all?(problems, fn {_, list} -> list == [] end) do
      Mix.shell().info(
        "areas.check: no new call into another area's internals " <>
          "(#{length(allowlist)} known violations in #{@allowlist_path})"
      )
    else
      Mix.raise(failure_message(problems))
    end
  end

  @doc false
  # The problems of one check: new violations, stale allowlist entries,
  # patterns that match no file, and allowlist entries added since the base.
  @spec problems(map()) :: keyword()
  def problems(check) do
    violations = violations(check.areas, check.references)
    pairs = MapSet.new(violations, &{&1.from, &1.module})
    allowed = MapSet.new(check.allowlist)

    [
      new: Enum.filter(violations, &(not MapSet.member?(allowed, {&1.from, &1.module}))),
      stale: check.allowlist |> Enum.reject(&MapSet.member?(pairs, &1)) |> Enum.sort(),
      unused: unused_patterns(check.areas, check.files),
      grown:
        check.base_allowlist
        |> grown(check.allowlist, Map.get(check, :renames, Renames.renames()))
        |> newly_inside(check)
    ]
  end

  # The references behind `mix xref graph`: first the file graph itself, as
  # `deploy.check_boundaries` reads it, then each file with the modules it
  # names and the file that defines each module.
  defp references do
    edges = xref_edges()
    manifest = Path.join(Mix.Project.manifest_path(), "compile.elixir")
    {modules, sources} = Mix.Compilers.Elixir.read_manifest(manifest)
    module_files = module_files(modules)

    for {file, entry} <- sources,
        caller?(file),
        ref <- named_modules(entry),
        target = module_files[ref],
        target != nil and MapSet.member?(edges, {file, target}),
        do: %{from: file, module: inspect(ref), to: target}
  end

  defp module_files(modules) do
    Map.new(modules, fn {mod, entry} -> {mod, hd(module(entry, :sources))} end)
  end

  defp caller?(file), do: String.starts_with?(file, "lib/") and file not in @not_callers

  defp named_modules(entry) do
    Enum.uniq(
      source(entry, :compile_references) ++
        source(entry, :export_references) ++ source(entry, :runtime_references)
    )
  end

  defp xref_edges do
    dot =
      Path.join(System.tmp_dir!(), "areas_check_xref_#{System.unique_integer([:positive])}.dot")

    shell = Mix.shell()

    try do
      Mix.shell(Mix.Shell.Quiet)
      Mix.Task.rerun("xref", ["graph", "--format", "dot", "--output", dot])
      dot |> File.read!() |> Deploy.parse_xref_dot() |> MapSet.new()
    after
      Mix.shell(shell)
      File.rm(dot)
    end
  end

  @doc false
  # Parses `.github/areas.txt` into a list of areas, in file order.
  @spec parse_areas(String.t()) :: [map()]
  def parse_areas(text) do
    text
    |> lines()
    |> Enum.reduce([], fn {line, number}, areas -> parse_area_line(line, number, areas) end)
    |> Enum.reverse()
    |> Enum.map(&%{&1 | files: Enum.reverse(&1.files)})
  end

  defp parse_area_line("[" <> rest, number, areas) do
    name = String.trim_trailing(rest, "]")

    if Enum.any?(areas, &(&1.name == name)) do
      raise ArgumentError, "#{@areas_path} line #{number}: area [#{name}] is declared twice"
    end

    [%{name: name, files: [], public: [], types: []}] ++ areas
  end

  defp parse_area_line(_line, number, []) do
    raise ArgumentError, "#{@areas_path} line #{number}: entry is not under an [area]"
  end

  defp parse_area_line(line, number, [area | rest]) do
    area =
      case String.split(line, ~r/\s+/, parts: 2) do
        ["files", pattern] -> %{area | files: [Lanes.compile(pattern) | area.files]}
        ["public", mod] -> %{area | public: area.public ++ [mod]}
        ["type", mod] -> %{area | types: area.types ++ [mod]}
        _ -> raise ArgumentError, "#{@areas_path} line #{number}: cannot read #{inspect(line)}"
      end

    [area | rest]
  end

  @doc false
  # Parses `.github/areas-allowlist.txt` into `{caller file, module}` pairs.
  @spec parse_allowlist(String.t()) :: [{String.t(), String.t()}]
  def parse_allowlist(text) do
    for {line, number} <- lines(text) do
      case String.split(line, "->", parts: 2) do
        [from, mod] ->
          {String.trim(from), String.trim(mod)}

        _ ->
          raise ArgumentError,
                "#{@allowlist_path} line #{number}: expected `caller file -> internal module`"
      end
    end
    |> Enum.uniq()
  end

  defp lines(text) do
    text
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.map(fn {line, n} -> {line |> String.replace(~r/#.*$/, "") |> String.trim(), n} end)
    |> Enum.reject(fn {line, _} -> line == "" end)
  end

  @doc false
  # The references that call an internal module of another area.
  @spec violations([map()], [map()]) :: [map()]
  def violations(areas, references) do
    references
    |> Enum.flat_map(fn ref ->
      target = area_of(areas, ref.to)
      caller = area_of(areas, ref.from)

      if target != nil and caller != target and not allowed_module?(target, ref.module),
        do: [Map.put(ref, :area, target)],
        else: []
    end)
    |> Enum.uniq_by(&{&1.from, &1.module})
    |> Enum.sort_by(&{&1.from, &1.module})
  end

  defp allowed_module?(area, mod), do: mod in area.public or mod in area.types

  defp area_of(areas, file) do
    Enum.find(areas, fn area ->
      Enum.any?(area.files, &Regex.match?(&1.regex, file))
    end)
  end

  defp unused_patterns(areas, files) do
    for area <- areas,
        pattern <- area.files,
        not Enum.any?(files, &Regex.match?(pattern.regex, &1)),
        do: "[#{area.name}] #{pattern.source}"
  end

  # The allowlist at the base, or nil when there is no base or the base has
  # no list yet (the first merge of the list).
  defp base_allowlist(nil), do: nil

  defp base_allowlist(base) do
    case System.cmd("git", ["show", "#{base}:#{@allowlist_path}"], stderr_to_stdout: true) do
      {text, 0} -> parse_allowlist(text)
      _ -> nil
    end
  end

  # New entries whose target module was already inside an area on the base.
  # An entry whose target was in no area on the base is accepted (decision 0023).
  defp newly_inside(grown, check) do
    unassigned = Map.get(check, :unassigned_on_base, MapSet.new())
    Enum.reject(grown, fn {_from, mod} -> MapSet.member?(unassigned, mod) end)
  end

  defp base_entries(base) do
    base |> base_allowlist() |> Moves.follow(Moves.moved_paths(base))
  end

  defp grown(nil, _allowlist, _renames), do: []

  defp grown(before, allowlist, renames) do
    before = MapSet.new(before, fn {from, mod} -> {from, Renames.rename_module(mod, renames)} end)
    allowlist |> Enum.reject(&MapSet.member?(before, &1)) |> Enum.sort()
  end

  @doc false
  @spec failure_message(keyword()) :: String.t()
  def failure_message(problems) do
    sections = [
      section(problems[:new], "New calls into another area's internals:", fn v ->
        "  #{v.from} -> #{v.module}  (area #{v.area.name}, public module: #{public_names(v.area)})"
      end),
      section(
        problems[:new],
        "Call the public module of the area instead. An exception needs Fredrik's OK in the PR.",
        nil
      ),
      section(
        problems[:stale],
        "Allowlist entries that are no longer violations (delete them from #{@allowlist_path}):",
        fn {from, mod} -> "  #{from} -> #{mod}" end
      ),
      section(problems[:unused], "Patterns that match no file (fix or remove them):", fn p ->
        "  #{p}"
      end),
      section(
        problems[:grown],
        "Allowlist entries added since the base (the list may only shrink; a new entry needs Fredrik's OK in the PR, unless its target module was in no area on the base):",
        fn {from, mod} -> "  #{from} -> #{mod}" end
      )
    ]

    Enum.join(["areas.check failed." | Enum.reject(List.flatten(sections), &is_nil/1)], "\n")
  end

  defp section([], _heading, _fun), do: []
  defp section(nil, _heading, _fun), do: []
  defp section(_list, heading, nil), do: [heading]
  defp section(list, heading, fun), do: [heading | Enum.map(list, fun)]

  defp public_names(%{public: []}), do: "none"
  defp public_names(%{public: public}), do: Enum.join(public, ", ")
end
