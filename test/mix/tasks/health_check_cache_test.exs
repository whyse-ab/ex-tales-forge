defmodule Mix.Tasks.Health.Check.CacheTest do
  # async: false - runs mix as a command in its own git repo for each test
  use ExUnit.Case, async: false
  @moduletag timeout: 300_000

  @root Path.expand("../../..", __DIR__)
  @cache "tmp/health-cache"

  # A small project with the health check tasks, a stub of the deploy lanes
  # that the spec check reads, and the router that the cycle check excludes.
  setup do
    dir = Path.join(System.tmp_dir!(), "health_cache_#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(dir, "lib/ex_tales_forge_web"))
    File.mkdir_p!(Path.join(dir, "lib/ex_tales_forge/ops"))
    on_exit(fn -> File.rm_rf!(dir) end)

    for task <- Path.wildcard(Path.join(@root, "lib/mix/tasks/health.check*.ex")) do
      File.cp!(task, Path.join(dir, "lib/" <> Path.basename(task)))
    end

    File.cp!(Path.join(@root, "mix.lock"), Path.join(dir, "mix.lock"))
    File.ln_s!(Path.join(@root, "deps"), Path.join(dir, "deps"))

    write(dir, ".gitignore", "/tmp/\n/_build/\n/deps\n")

    write(dir, "mix.exs", """
    defmodule Small.MixProject do
      use Mix.Project

      def project do
        [app: :small, version: "0.1.0", elixir: "~> 1.18", deps: deps()]
      end

      defp deps do
        [{:jason, "~> 1.2"}, {:credo, "~> 1.7", only: [:dev, :test], runtime: false}]
      end
    end
    """)

    write(dir, "lib/ex_tales_forge_web/router.ex", "defmodule TalesForgeWeb.Router do\nend\n")

    write(dir, "lib/ex_tales_forge/ops/deploy.ex", """
    defmodule TalesForge.Ops.Deploy do
      def lanes, do: []
      def admin_file?(_lanes, _file), do: false
    end
    """)

    write(dir, "lib/a.ex", a_source(""))
    git!(dir, ["init", "--quiet"])
    base = commit(dir)
    {:ok, dir: dir, base: base}
  end

  # A function with some ABC size, so a change to its body changes the score.
  defp a_source(extra, doc \\ "Adds.") do
    """
    defmodule A do
      @moduledoc "A."
      @doc "#{doc}"
      @spec add(integer(), integer()) :: integer()
      def add(a, b) do
        c = a + b
        #{extra}
        c
      end
    end
    """
  end

  defp write(dir, path, content), do: File.write!(Path.join(dir, path), content)

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp commit(dir) do
    git!(dir, ["add", "-A"])

    git!(dir, [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@t",
      "commit",
      "--quiet",
      "--allow-empty",
      "-m",
      "c"
    ])

    git!(dir, ["rev-parse", "HEAD"])
  end

  # Runs the check and returns {exit status, health output}. The lines that
  # Mix prints while it compiles depend on what changed since the last run,
  # so they are left out.
  defp health(dir, ref) do
    {out, status} =
      System.cmd("mix", ["health.check", "--base", ref],
        cd: dir,
        env: [{"MIX_ENV", "test"}],
        stderr_to_stdout: true
      )

    lines = String.split(out, "
")
    start = Enum.find_index(lines, &health_line?/1) || length(lines)
    {status, lines |> Enum.drop(start) |> Enum.join("
")}
  end

  defp health_line?(line) do
    String.starts_with?(line, [
      "Code health",
      "net:",
      "lib/",
      "limit ",
      "new ",
      "** (Mix)",
      "Could not measure"
    ]) or line =~ "ceiling"
  end

  defp entries(dir) do
    dir
    |> Path.join("#{@cache}/*.json")
    |> Path.wildcard()
    |> Enum.map(&Path.basename/1)
    |> Enum.sort()
  end

  defp contents(dir), do: Map.new(entries(dir), &{&1, File.read!(Path.join([dir, @cache, &1]))})

  # The same run with no saved entries, for comparison.
  defp without_cache(dir, ref) do
    saved = Path.join(dir, "saved-cache")
    File.rm_rf!(saved)
    if File.dir?(Path.join(dir, @cache)), do: File.rename!(Path.join(dir, @cache), saved)
    result = health(dir, ref)
    File.rm_rf!(Path.join(dir, @cache))
    if File.dir?(saved), do: File.rename!(saved, Path.join(dir, @cache))
    result
  end

  test "1-2: the first run saves one entry, the second reuses it with the same result", %{
    dir: dir,
    base: base
  } do
    first = health(dir, base)
    assert {0, out} = first
    assert out =~ "Code health: no worse than"
    assert [entry] = entries(dir)
    saved = contents(dir)
    assert {:ok, %{}} = saved[entry] |> Jason.decode()

    # A changed working tree that adds a new file: no touched file at the base.
    write(dir, "lib/b.ex", "defmodule B do\nend\n")
    second = health(dir, base)
    assert second == first
    assert contents(dir) == saved
    assert second == without_cache(dir, base)
  end

  test "3-4: the net rule and the docs-only exception hold on a reused entry", %{
    dir: dir,
    base: base
  } do
    assert {0, _} = health(dir, base)
    saved = contents(dir)

    write(dir, "lib/a.ex", a_source("d = c * 2 + a - b\n_e = d * d"))
    worse = health(dir, base)
    assert {status, out} = worse
    assert status != 0
    assert out =~ "the PR must lower them by at least 1 in total"
    assert contents(dir) == saved
    assert worse == without_cache(dir, base)

    write(dir, "lib/a.ex", a_source("", "Adds two numbers."))
    docs = health(dir, base)
    assert {0, out} = docs
    assert out =~ "Code health: no worse than"
    assert contents(dir) == saved
    assert docs == without_cache(dir, base)
  end

  test "5: another base commit saves its own entry", %{dir: dir, base: base} do
    assert {0, _} = health(dir, base)
    [first] = entries(dir)

    write(dir, "lib/b.ex", "defmodule B do\nend\n")
    other = commit(dir)
    result = health(dir, other)
    assert {0, _} = result
    assert length(entries(dir)) == 2
    assert first in entries(dir)
    assert result == without_cache(dir, other)
  end

  test "6: a corrupt entry is ignored and replaced", %{dir: dir, base: base} do
    good = health(dir, base)
    [entry] = entries(dir)
    path = Path.join([dir, @cache, entry])
    saved = File.read!(path)

    for corrupt <- [binary_part(saved, 0, div(byte_size(saved), 2)), "not json", "[1, 2]"] do
      File.write!(path, corrupt)
      assert health(dir, base) == good
      assert File.read!(path) == saved
    end
  end

  test "7: a base that cannot be measured fails and saves no entry", %{dir: dir} do
    write(dir, "lib/broken.ex", "defmodule Broken do\n  def f(, do: 1\nend\n")
    broken = commit(dir)
    git!(dir, ["rm", "--quiet", "lib/broken.ex"])
    write(dir, "lib/a.ex", a_source(""))

    assert {status, out} = health(dir, broken)
    assert status != 0
    assert out =~ "Could not measure"
    assert entries(dir) == []
  end

  test "8: at most 5 entries remain, the most recently used", %{dir: dir, base: base} do
    bases =
      for n <- 1..6 do
        write(dir, "lib/b.ex", "defmodule B do\n  def f, do: #{n}\nend\n")
        commit(dir)
      end

    for b <- Enum.take(bases, 5), do: health(dir, b)
    assert length(entries(dir)) == 5

    # Use the oldest again, so the second one is now the least recently used.
    health(dir, hd(bases))
    health(dir, Enum.at(bases, 5))
    left = entries(dir)
    assert length(left) == 5
    assert Enum.any?(left, &String.starts_with?(&1, hd(bases)))
    refute Enum.any?(left, &String.starts_with?(&1, Enum.at(bases, 1)))
    assert Enum.any?(left, &String.starts_with?(&1, Enum.at(bases, 5)))
    assert base != hd(bases)
  end

  test "9: tmp/health-cache is git-ignored" do
    {_, status} = System.cmd("git", ["check-ignore", "-q", "tmp/health-cache/x"], cd: @root)
    assert status == 0
    {out, 0} = System.cmd("git", ["status", "--ignored", "--short"], cd: @root)
    refute out =~ "?? tmp/health-cache"
  end
end
