defmodule TalesForge.Ops.Deploy.Lanes.ShellGuardTest do
  @moduledoc """
  The deploy lane modules share `TalesForge.Ops.Deploy.Lanes.Shell` for git, the
  GitHub Actions output files and optional inputs. Four lane CLIs each kept
  private copies (`git/1` four times, `append_env/2` four times,
  `blank_to_nil/1` twice); this keeps a fifth from growing back.

  The copies were cheap because the `.github/scripts/*.exs` lane scripts run
  under plain `elixir` and load lib files one by one with
  `Code.require_file/2`: a shared module meant one more line in each script.
  The second test checks those lists, so a missing line fails here rather than
  in a production deploy.
  """
  use ExUnit.Case, async: true

  @home TalesForge.Ops.Deploy.Lanes.Shell
  @copy ~r/^\s*defp?\s+(git|append_env|blank_to_nil)\(/m

  test "no deploy lane module keeps its own Shell helper" do
    {out, 0} =
      System.cmd("git", [
        "ls-files",
        "lib/ex_tales_forge/ops/deploy/lanes.ex",
        "lib/ex_tales_forge/ops/deploy/security.ex",
        "lib/ex_tales_forge/ops/deploy/auto.ex"
      ])

    copies =
      for file <- String.split(out, "\n", trim: true),
          File.regular?(file),
          {module, source} <- top_modules(File.read!(file)),
          module != inspect(@home),
          [_, name] <- Regex.scan(@copy, source),
          uniq: true,
          do: "#{file}: #{name}"

    assert copies == [], """
    These deploy lane files define their own helper:

    #{Enum.join(copies, "\n")}

    Call TalesForge.Ops.Deploy.Lanes.Shell.git/1, append_env/2 or blank_to_nil/1 instead.
    """
  end

  test "every lane script requires the lib files its modules use" do
    missing =
      for script <- Path.wildcard(".github/scripts/*.exs"),
          required = required_files(File.read!(script)),
          file <- required,
          dep <- lib_dependencies(file),
          dep not in required,
          uniq: true,
          do: "#{script}: #{file} uses #{dep}"

    assert missing == [], """
    These plain-elixir lane scripts load a file without the files it uses:

    #{Enum.join(missing, "\n")}

    Add a Code.require_file/2 line for each, before the file that uses it.
    """
  end

  defp required_files(script) do
    for [path] <-
          Regex.scan(~r/(ops\/deploy\/[\w\/]*\.ex)\b/, script, capture: :all_but_first),
        uniq: true,
        do: "lib/ex_tales_forge/" <> path
  end

  defp lib_dependencies(file) do
    source = File.read!(file)
    aliases = Regex.scan(~r/^\s*alias (TalesForge\.[\w.]+)$/m, source, capture: :all_but_first)
    calls = Regex.scan(~r/(TalesForge\.[A-Z][\w.]*)\.[a-z_]+\(/, source, capture: :all_but_first)

    for [module] <- aliases ++ calls,
        path = source_file(module),
        path != file,
        File.regular?(path),
        uniq: true,
        do: path
  end

  # Each top-level module of a file, with its source text.
  defp top_modules(source) do
    ~r/^defmodule ([\w.]+) do$/m
    |> Regex.split(source, include_captures: true, trim: true)
    |> Enum.chunk_every(2)
    |> Enum.flat_map(fn
      [head, body] ->
        [{hd(Regex.run(~r/defmodule ([\w.]+)/, head, capture: :all_but_first)), body}]

      [_preamble] ->
        []
    end)
  end

  # The lib file that defines `module` (several modules share a file), or "" if none.
  defp source_file(module) do
    mod = Module.concat([module])

    with {:module, ^mod} <- Code.ensure_loaded(mod),
         source when is_list(source) <- mod.module_info(:compile)[:source] do
      Path.relative_to_cwd(List.to_string(source))
    else
      _ -> ""
    end
  end
end
