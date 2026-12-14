defmodule Mix.Tasks.Areas.Check.Moves do
  @moduledoc """
  Caller paths that moved, for `mix areas.check --base REF` (issue 897).

  The base allowlist names each caller by its path. When a caller file moves,
  its allowlist entries get the new path. This module finds the new path of
  each `lib/` file that the base has and that is gone now, by the modules the
  file defined, under the new names of `Mix.Tasks.Health.Check.Renames`. So a
  moved caller file is not a new allowlist entry.
  """

  alias Mix.Tasks.Health.Check.Renames

  @doc "The base allowlist, with each caller path at its new path."
  @spec follow([{String.t(), String.t()}] | nil, map()) :: [{String.t(), String.t()}] | nil
  def follow(nil, _moved), do: nil
  def follow(allowlist, moved), do: Enum.map(allowlist, &follow_move(&1, moved))

  defp follow_move({from, mod}, moved), do: {Map.get(moved, from, from), mod}

  @doc """
  The new path of each `lib/` file that the base has and that is gone now,
  found by the modules the file defined, under their new names. A file
  whose modules are gone, or live in more than one file now, is not mapped.
  """
  @spec moved_paths(String.t() | nil) :: %{String.t() => String.t()}
  def moved_paths(nil), do: %{}

  def moved_paths(base) do
    renames = Renames.renames()
    now = lib_files(git!(["ls-files", "lib"]))
    base_lib = git!(["ls-tree", "-r", "--name-only", base, "--", "lib"])
    gone = base_lib |> lib_files() |> Enum.reject(&(&1 in now))
    now_files = module_files(Enum.map(now, &{&1, File.read!(&1)}), renames)
    base_texts = Enum.map(gone, &{&1, git!(["show", "#{base}:#{&1}"])})

    for {file, text} <- base_texts,
        [target] <- [targets(text, renames, now_files)],
        into: %{},
        do: {file, target}
  end

  defp targets(text, renames, now_files) do
    text
    |> defined_modules()
    |> Enum.map(&Renames.rename_module(&1, renames))
    |> Enum.flat_map(&Map.get(now_files, &1, []))
    |> Enum.uniq()
  end

  defp module_files(texts, renames) do
    for {file, text} <- texts,
        mod <- defined_modules(text),
        reduce: %{} do
      acc -> Map.update(acc, Renames.rename_module(mod, renames), [file], &[file | &1])
    end
  end

  defp lib_files(text) do
    text |> String.split("\n", trim: true) |> Enum.filter(&String.ends_with?(&1, [".ex", ".exs"]))
  end

  defp git!(args) do
    {out, 0} = System.cmd("git", args, stderr_to_stdout: true)
    out
  end

  defp defined_modules(text) do
    ~r/^\s*defmodule\s+([A-Z][\w.]*)/m |> Regex.scan(text) |> Enum.map(&Enum.at(&1, 1))
  end
end
