defmodule TalesForge.DeployLanes.ShellGuardTest do
  @moduledoc """
  The deploy lane modules share `TalesForge.DeployLanes.Shell` for git, the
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

  @home "lib/ex_tales_forge/deploy_lanes/shell.ex"
  @copy ~r/^\s*defp?\s+(git|append_env|blank_to_nil)\(/m

  test "no deploy lane module keeps its own Shell helper" do
    {out, 0} =
      System.cmd("git", [
        "ls-files",
        "lib/ex_tales_forge/deploy_lanes.ex",
        "lib/ex_tales_forge/deploy_lanes/*.ex"
      ])

    copies =
      for file <- String.split(out, "\n", trim: true),
          file != @home,
          File.regular?(file),
          [_, name] <- Regex.scan(@copy, File.read!(file)),
          uniq: true,
          do: "#{file}: #{name}"

    assert copies == [], """
    These deploy lane files define their own helper:

    #{Enum.join(copies, "\n")}

    Call TalesForge.DeployLanes.Shell.git/1, append_env/2 or blank_to_nil/1 instead.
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
          Regex.scan(~r/(deploy_lanes[\w\/]*\.ex|dep_warnings\.ex)\b/, script,
            capture: :all_but_first
          ),
        uniq: true,
        do: "lib/ex_tales_forge/" <> path
  end

  defp lib_dependencies(file) do
    source = File.read!(file)
    aliases = Regex.scan(~r/^\s*alias (TalesForge\.[\w.]+)$/m, source, capture: :all_but_first)
    calls = Regex.scan(~r/(TalesForge\.[A-Z][\w.]*)\.[a-z_]+\(/, source, capture: :all_but_first)

    for [module] <- aliases ++ calls,
        path = "lib/ex_" <> Macro.underscore(module) <> ".ex",
        path != file,
        File.regular?(path),
        uniq: true,
        do: path
  end
end
