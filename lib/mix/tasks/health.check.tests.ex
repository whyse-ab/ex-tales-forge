defmodule Mix.Tasks.Health.Check.Tests do
  @moduledoc """
  The `test/` ratchet (test health in `docs/principles.md`, decision 0108).
  It compares the changed `test/**/*.exs` files at the merge base with
  `ref` and in the working tree. The base is the allow-list, so old files
  keep their state and each fix lowers the floor.

    * A test file that is `async: false` on the PR must also be
      `async: false` at the base, or carry a reason comment
      `# async: false - <reason>` on its `use ...Case` line or on the line
      directly above it. A `use ...Case` without `async: true` is
      `async: false` (the ExUnit default).
    * A test file must not have more `Process.sleep` calls than at the
      base. The calls are counted in the AST, so comments and strings do
      not count.
  """

  @reason ~r/#\s*async: false - \S/
  @use_case ~r/^\s*use\s+[\w.]+Case\b/

  @doc "The problems in the changed `test/` files since the merge base with `ref`."
  @spec check(String.t()) :: [String.t()]
  def check(ref) do
    {out, 0} = git(["merge-base", ref, "HEAD"])
    base = String.trim(out)
    {names, 0} = git(["diff", "--name-only", "--no-renames", base, "--", "test/*.exs"])
    paths = String.split(names, "\n", trim: true)

    errors(
      Map.new(paths, &{&1, show(base, &1)}),
      Map.new(paths, &{&1, pr_source(&1)})
    )
  end

  @doc """
  The problems when the files go from `base` to `pr` (path => source, or
  `nil` when the file does not exist on that side).
  """
  @spec errors(%{Path.t() => String.t() | nil}, %{Path.t() => String.t() | nil}) :: [String.t()]
  def errors(base, pr) do
    pr
    |> Enum.reject(fn {_path, source} -> is_nil(source) end)
    |> Enum.sort()
    |> Enum.flat_map(fn {path, source} -> file_errors(path, base[path], source) end)
  end

  defp file_errors(path, base, pr) do
    async_error(path, base, pr) ++ sleep_error(path, base, pr)
  end

  defp async_error(path, base, pr) do
    if async(pr) == :sync and async(base) != :sync,
      do: ["#{path}: new async: false test without a \"# async: false - <reason>\" comment"],
      else: []
  end

  defp sleep_error(path, base, pr) do
    {was, now} = {sleeps(base), sleeps(pr)}

    if now > was,
      do: ["#{path}: Process.sleep calls rose from #{was} to #{now}; sync with messages instead"],
      else: []
  end

  @doc ~S"""
  The async state of a test source: `:async`, `:annotated` (async: false
  with a reason comment), `:sync`, or `:none` (no `use ...Case` line or no source).

      iex> Mix.Tasks.Health.Check.Tests.async("use ExUnit.Case, async: true")
      :async
      iex> Mix.Tasks.Health.Check.Tests.async("use ExUnit.Case")
      :sync
      iex> Mix.Tasks.Health.Check.Tests.async("# async: false - named process\nuse ExUnit.Case, async: false")
      :annotated
  """
  @spec async(String.t() | nil) :: :async | :annotated | :sync | :none
  def async(nil), do: :none

  def async(source) do
    lines = String.split(source, "\n")

    case Enum.find_index(lines, &Regex.match?(@use_case, &1)) do
      nil -> :none
      i -> state(Enum.at(lines, i), if(i > 0, do: Enum.at(lines, i - 1), else: ""))
    end
  end

  defp state(line, above) do
    cond do
      line =~ ~r/async:\s*true/ -> :async
      Regex.match?(@reason, line) or Regex.match?(@reason, above) -> :annotated
      true -> :sync
    end
  end

  @doc ~S"""
  The number of `Process.sleep` calls in a source, read from the AST
  (0 for `nil` or a source that does not parse).

      iex> Mix.Tasks.Health.Check.Tests.sleeps("# Process.sleep(1)\nProcess.sleep(10)")
      1
  """
  @spec sleeps(String.t() | nil) :: non_neg_integer()
  def sleeps(nil), do: 0

  def sleeps(source) do
    case Code.string_to_quoted(source) do
      {:ok, ast} -> ast |> Macro.prewalk(0, &count/2) |> elem(1)
      _error -> 0
    end
  end

  defp count({{:., _, [{:__aliases__, _, [:Process]}, :sleep]}, _, _} = node, n),
    do: {node, n + 1}

  defp count(node, n), do: {node, n}

  defp show(base, path) do
    case git(["show", "#{base}:#{path}"]) do
      {source, 0} -> source
      _missing -> nil
    end
  end

  defp pr_source(path), do: if(File.exists?(path), do: File.read!(path))

  defp git(args), do: System.cmd("git", args, stderr_to_stdout: true)
end
