defmodule Mix.Tasks.Areas.Check.Moves do
  @moduledoc """
  Caller paths that moved, for `mix areas.check --base REF` (issue 897).

  The base allowlist names each caller by its path. When a caller file moves,
  its allowlist entries get the new path. This module finds the new path of
  each `lib/` file that the base has and that is gone now, by the modules the
  file defined, under the new names of `Mix.Tasks.Health.Check.Renames`. So a
  moved caller file is not a new allowlist entry.
  """

  alias Mix.Tasks.Health.Check.Params
  alias Mix.Tasks.Health.Check.Renames
  alias TalesForge.Ops.Deploy.Lanes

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

  @doc """
  The modules, under their new names, that the base defined in a `lib/`
  file that no area of the base's `.github/areas.txt` holds.
  """
  @spec unassigned_modules(String.t() | nil) :: MapSet.t(String.t())
  def unassigned_modules(nil), do: MapSet.new()

  def unassigned_modules(base) do
    case System.cmd("git", ["show", "#{base}:.github/areas.txt"], stderr_to_stdout: true) do
      {areas_text, 0} -> unassigned(base, area_patterns(areas_text))
      _ -> MapSet.new()
    end
  end

  # The `files` patterns of the base's `.github/areas.txt`.
  defp area_patterns(text) do
    for "files " <> pattern <- text |> String.split("
") |> Enum.map(&String.trim/1),
        do: Lanes.compile(String.trim(pattern))
  end

  defp unassigned(base, patterns) do
    renames = Renames.renames()

    for file <- git!(["ls-tree", "-r", "--name-only", base, "--", "lib"]) |> lib_files(),
        not Enum.any?(patterns, &Regex.match?(&1.regex, file)),
        mod <- git!(["show", "#{base}:#{file}"]) |> defined_modules(),
        into: MapSet.new(),
        do: Renames.rename_module(mod, renames)
  end

  defp lib_files(text) do
    text |> String.split("\n", trim: true) |> Enum.filter(&String.ends_with?(&1, [".ex", ".exs"]))
  end

  defp git!(args) do
    {out, 0} = System.cmd("git", args, stderr_to_stdout: true)
    out
  end

  # A nested defmodule gets the full name of its parent module (Params.modules/2),
  # so two nested modules with the same short name in different files stay different.
  defp defined_modules(text) do
    case Code.string_to_quoted(text) do
      {:ok, ast} -> ast |> Params.modules(nil) |> Enum.map(&elem(&1, 0))
      {:error, _} -> []
    end
  end
end
