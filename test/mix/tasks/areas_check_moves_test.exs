defmodule Mix.Tasks.Areas.Check.MovesTest do
  # The tests change the working directory, so they do not run async.
  use ExUnit.Case, async: false

  alias Mix.Tasks.Areas.Check.Moves

  # Each test makes a git repo with a base commit, then moves files on disk
  # and in the index. Module names use the real renames list.
  setup do
    dir = Path.join(System.tmp_dir!(), "areas_moves_#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    git!(dir, ["init", "--quiet"])
    {:ok, dir: dir}
  end

  test "no base returns no moves" do
    assert Moves.moved_paths(nil) == %{}
  end

  test "a moved file maps to its new path", %{dir: dir} do
    write(dir, "lib/costs.ex", "defmodule TalesForge.Costs do\nend\n")
    write(dir, "lib/keep.ex", "defmodule TalesForge.Keep do\nend\n")
    base = commit(dir)

    move(
      dir,
      "lib/costs.ex",
      "lib/ops/admin/costs.ex",
      "defmodule TalesForge.Ops.Admin.Costs do\nend\n"
    )

    assert moved_paths(dir, base) == %{"lib/costs.ex" => "lib/ops/admin/costs.ex"}
  end

  test "files that merge into one file all map to that file", %{dir: dir} do
    write(dir, "lib/product_api.ex", "defmodule TalesForge.ProductApi do\nend\n")
    write(dir, "lib/product_api/costs.ex", "defmodule TalesForge.ProductApi.Costs do\nend\n")
    base = commit(dir)

    git!(dir, ["rm", "--quiet", "lib/product_api.ex", "lib/product_api/costs.ex"])

    write(dir, "lib/ops/admin/product_api.ex", """
    defmodule TalesForge.Ops.Admin.ProductApi do
    end

    defmodule TalesForge.Ops.Admin.ProductApi.Costs do
    end
    """)

    git!(dir, ["add", "lib"])

    assert moved_paths(dir, base) == %{
             "lib/product_api.ex" => "lib/ops/admin/product_api.ex",
             "lib/product_api/costs.ex" => "lib/ops/admin/product_api.ex"
           }
  end

  test "a file whose modules now live in more than one file is not mapped", %{dir: dir} do
    write(dir, "lib/online.ex", """
    defmodule TalesForge.Online do
    end

    defmodule TalesForge.Online.Peer do
    end
    """)

    base = commit(dir)

    git!(dir, ["rm", "--quiet", "lib/online.ex"])
    write(dir, "lib/ops/admin/online.ex", "defmodule TalesForge.Ops.Admin.Online do\nend\n")

    write(
      dir,
      "lib/ops/admin/online/peer.ex",
      "defmodule TalesForge.Ops.Admin.Online.Peer do\nend\n"
    )

    git!(dir, ["add", "lib"])

    assert moved_paths(dir, base) == %{}
  end

  test "moved files with a nested module of the same short name map to their own targets", %{
    dir: dir
  } do
    write(dir, "lib/turn/rules/growth.ex", """
    defmodule TalesForge.Turn.Rules.Progression do
      defmodule Run do
      end
    end
    """)

    write(dir, "lib/ops/deploy/lanes.ex", """
    defmodule TalesForge.Ops.Deploy.Lanes do
      defmodule Run do
      end
    end
    """)

    base = commit(dir)

    move(dir, "lib/turn/rules/growth.ex", "lib/game/rules/growth.ex", """
    defmodule TalesForge.Game.Rules.Progression do
      defmodule Run do
      end
    end
    """)

    git!(dir, ["add", "lib"])

    assert moved_paths(dir, base) == %{"lib/turn/rules/growth.ex" => "lib/game/rules/growth.ex"}
  end

  test "a deleted file whose modules are gone is not mapped", %{dir: dir} do
    write(dir, "lib/coerce.ex", "defmodule TalesForge.Coerce do\nend\n")
    write(dir, "lib/keep.ex", "defmodule TalesForge.Keep do\nend\n")
    base = commit(dir)

    git!(dir, ["rm", "--quiet", "lib/coerce.ex"])

    assert moved_paths(dir, base) == %{}
  end

  test "unassigned_modules holds the base modules from files in no area, under new names", %{
    dir: dir
  } do
    write(dir, ".github/areas.txt", "[world]\nfiles lib/world/\n")
    write(dir, "lib/world/clock.ex", "defmodule TalesForge.World.Clock do\nend\n")
    write(dir, "lib/coerce.ex", "defmodule TalesForge.Coerce do\nend\n")
    git!(dir, ["add", ".github"])
    base = commit(dir)

    mods = File.cd!(dir, fn -> Moves.unassigned_modules(base) end)

    assert MapSet.member?(mods, "TalesForge.Game.Rules.Coerce")
    refute MapSet.member?(mods, "TalesForge.World.Clock")
    assert Moves.unassigned_modules(nil) == MapSet.new()
  end

  defp moved_paths(dir, base), do: File.cd!(dir, fn -> Moves.moved_paths(base) end)

  defp move(dir, from, to, text) do
    git!(dir, ["rm", "--quiet", from])
    write(dir, to, text)
    git!(dir, ["add", to])
  end

  defp write(dir, path, text) do
    full = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, text)
  end

  defp commit(dir) do
    git!(dir, ["add", "lib"])

    git!(dir, [
      "-c",
      "user.name=Test",
      "-c",
      "user.email=test@example.com",
      "commit",
      "--quiet",
      "--no-gpg-sign",
      "-m",
      "base"
    ])

    dir |> git!(["rev-parse", "HEAD"]) |> String.trim()
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end
end
