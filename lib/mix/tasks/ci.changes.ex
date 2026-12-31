defmodule Mix.Tasks.Ci.Changes do
  @moduledoc """
  Finds the git base and the affected tests for `mix ci` and runs its checks.
  """

  @doc false
  @spec parse!([String.t()]) :: {boolean(), keyword()}
  def parse!(args) do
    {opts, _} = OptionParser.parse!(args, strict: [fast: :boolean, changed: :boolean])
    {changed, check_opts} = Keyword.pop(opts, :changed, false)
    :ok = validate!(changed, check_opts)
    {changed, check_opts}
  end

  defp validate!(true, opts) do
    if opts[:fast] != true do
      Mix.raise(
        "mix ci: use --changed together with --fast, for example mix ci --fast --changed. Full mix ci runs every test."
      )
    end

    :ok
  end

  defp validate!(_changed, _opts), do: :ok

  @doc false
  @spec affected_tests(String.t()) :: [String.t()]
  def affected_tests(base) do
    changed = git_files(["diff", "--name-only", "--no-renames", "-z", base, "--"])
    untracked = git_files(["ls-files", "--others", "--exclude-standard", "-z"])

    (changed ++ untracked)
    |> Enum.flat_map(&mirror_test/1)
    |> Enum.filter(&File.regular?/1)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp mirror_test("test/" <> _ = path) do
    if String.ends_with?(path, "_test.exs"), do: [path], else: []
  end

  defp mirror_test("lib/" <> path) do
    if String.ends_with?(path, ".ex"),
      do: ["test/" <> String.replace_suffix(path, ".ex", "_test.exs")],
      else: []
  end

  defp mirror_test(_path), do: []

  defp git_files(args), do: args |> git!() |> String.split(<<0>>, trim: true)

  @doc false
  @spec mix(String.t(), String.t()) :: non_neg_integer()
  def mix(check, base) do
    command = "mix " <> String.replace(check, "<base>", base)
    shell = Mix.shell()
    shell.info("\n==> #{command}")
    shell.cmd(command, env: [{"MIX_ENV", "test"}])
  end

  @doc false
  @spec merge_base() :: String.t()
  def merge_base do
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
