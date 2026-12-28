defmodule Mix.Tasks.Health.Check.BaseCache do
  @moduledoc """
  The numbers of the base commit for mix health.check: measured in a
  temporary worktree, and saved under tmp/health-cache/ for later runs
  with the same base commit, MIX_ENV and toolchain (decision 0147).
  """

  @cache_dir "tmp/health-cache"
  @cache_keep 5

  @spec numbers(String.t()) :: map()
  def numbers(ref) do
    case read_cache(ref) do
      {:ok, numbers} ->
        numbers

      :miss ->
        {json, numbers} = measure(ref)
        write_cache(ref, json)
        numbers
    end
  end

  defp cache_path(ref) do
    case git(["rev-parse", "--verify", "--quiet", ref <> "^{commit}"]) do
      {sha, 0} ->
        parts = [String.trim(sha), Mix.env(), System.version(), :erlang.system_info(:otp_release)]
        Path.join(@cache_dir, Enum.map_join(parts, "-", &to_string/1) <> ".json")

      _ ->
        nil
    end
  end

  defp read_cache(ref) do
    with path when is_binary(path) <- cache_path(ref),
         {:ok, json} <- File.read(path),
         {:ok, %{} = numbers} <- Jason.decode(json) do
      mark_used(path)
      {:ok, numbers}
    else
      _ -> :miss
    end
  end

  defp write_cache(ref, json) do
    with path when is_binary(path) <- cache_path(ref),
         :ok <- File.mkdir_p(@cache_dir) do
      tmp = path <> "." <> Integer.to_string(System.unique_integer([:positive])) <> ".tmp"
      File.write!(tmp, json)
      File.rename!(tmp, path)
      mark_used(path)
      prune_cache()
    end

    :ok
  rescue
    _ -> :ok
  end

  defp mark_used(path) do
    next =
      (@cache_dir
       |> Path.join("*.used-*")
       |> Path.wildcard()
       |> Enum.map(&counter/1)
       |> Enum.max(fn -> 0 end)) + 1

    markers(path) |> Enum.each(&File.rm/1)
    File.write(path <> ".used-" <> Integer.to_string(next), "")
  end

  defp markers(path), do: Path.wildcard(path <> ".used-*")

  defp counter(marker), do: marker |> String.split("-") |> List.last() |> String.to_integer()

  defp used_at(path) do
    path
    |> markers()
    |> Enum.map(&counter/1)
    |> Enum.max(fn -> 0 end)
  end

  defp prune_cache do
    @cache_dir
    |> Path.join("*.json")
    |> Path.wildcard()
    |> Enum.sort_by(&used_at/1, :desc)
    |> Enum.drop(@cache_keep)
    |> Enum.each(fn path ->
      File.rm(path)
      markers(path) |> Enum.each(&File.rm/1)
    end)
  end

  defp measure(ref) do
    dir =
      Path.join(
        System.tmp_dir!(),
        "health-base-" <> Integer.to_string(System.unique_integer([:positive]))
      )

    out = dir <> ".json"
    {_, 0} = git(["worktree", "add", "--detach", "--quiet", dir, ref])

    try do
      File.mkdir_p!(Path.join(dir, "_build"))
      {_, 0} = System.cmd("cp", ["-a", Mix.Project.build_path(), Path.join(dir, "_build")])
      run_base(dir, out, ref)
    after
      git(["worktree", "remove", "--force", dir])
      File.rm(out)
    end
  end

  defp run_base(dir, out, ref) do
    tasks = if share_deps(dir), do: [], else: ["deps.get", "+"]
    env = [{"MIX_ENV", to_string(Mix.env())}]
    args = ["do"] ++ tasks ++ ["compile", "+", "health.check", "--out", out]

    case System.cmd("mix", args, cd: dir, env: env, stderr_to_stdout: true) do
      {_, 0} ->
        json = File.read!(out)
        {json, Jason.decode!(json)}

      {log, _} ->
        Mix.raise("Could not measure " <> ref <> ":\n" <> log)
    end
  end

  defp share_deps(dir) do
    same = File.read(Path.join(dir, "mix.lock")) == File.read("mix.lock")
    if same, do: File.ln_s!(Path.expand(Mix.Project.deps_path()), Path.join(dir, "deps"))
    same
  end

  defp git(args), do: System.cmd("git", args, stderr_to_stdout: true)
end
