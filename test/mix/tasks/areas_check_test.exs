defmodule Mix.Tasks.Areas.CheckTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Areas.Check
  alias Mix.Tasks.Areas.Check.Moves

  @areas """
  [turn]
  files lib/turn/
  public TalesForge.Turn

  [world]
  files lib/world.ex
  files lib/world/
  public TalesForge.World
  type TalesForge.World.Position
  """

  @files ["lib/turn/run.ex", "lib/world.ex", "lib/world/clock.ex", "lib/app.ex"]

  # caller file, module it names, file that defines the module
  @references [
    %{from: "lib/turn/run.ex", module: "TalesForge.World", to: "lib/world.ex"},
    %{from: "lib/turn/run.ex", module: "TalesForge.World.Position", to: "lib/world/clock.ex"},
    %{from: "lib/turn/run.ex", module: "TalesForge.World.Clock", to: "lib/world/clock.ex"},
    %{from: "lib/app.ex", module: "TalesForge.World.Clock", to: "lib/world/clock.ex"}
  ]

  @allowlist [
    {"lib/turn/run.ex", "TalesForge.World.Clock"},
    {"lib/app.ex", "TalesForge.World.Clock"}
  ]

  defp problems(opts) do
    Check.problems(%{
      areas: Check.parse_areas(@areas),
      references: Keyword.get(opts, :references, @references),
      allowlist: Keyword.get(opts, :allowlist, @allowlist),
      files: @files,
      base_allowlist: Keyword.get(opts, :base_allowlist, @allowlist)
    })
  end

  defp clean?(problems), do: Enum.all?(problems, fn {_, list} -> list == [] end)

  test "a clean state passes: public modules and types are free, known violations are allowed" do
    assert clean?(problems([]))
    assert Check.violations(Check.parse_areas(@areas), @references) |> length() == 2
  end

  test "a new call into another area's internals fails and names the caller, the module and the public module" do
    new = %{from: "lib/turn/other.ex", module: "TalesForge.World.Clock", to: "lib/world/clock.ex"}
    problems = problems(references: [new | @references])

    assert [%{from: "lib/turn/other.ex"}] = problems[:new]
    message = Check.failure_message(problems)
    assert message =~ "lib/turn/other.ex -> TalesForge.World.Clock"
    assert message =~ "public module: TalesForge.World"
  end

  test "a stale allowlist entry fails and says to delete it" do
    stale = {"lib/turn/gone.ex", "TalesForge.World.Clock"}
    problems = problems(allowlist: [stale | @allowlist], base_allowlist: [stale | @allowlist])

    assert problems[:stale] == [stale]
    assert Check.failure_message(problems) =~ "delete them"
  end

  test "an allowlist entry added since the base fails" do
    added = {"lib/app.ex", "TalesForge.World.Clock"}
    problems = problems(base_allowlist: @allowlist -- [added])

    assert problems[:grown] == [added]
    assert problems[:new] == []
  end

  test "an allowlist entry for a renamed module is not a new entry" do
    base = [{"lib/app.ex", "TalesForge.Clock.Tick"} | @allowlist]
    renamed = [{"lib/app.ex", "TalesForge.World.Clock.Tick"} | @allowlist]

    problems =
      Check.problems(%{
        areas: Check.parse_areas(@areas),
        references: @references,
        allowlist: renamed,
        files: @files,
        base_allowlist: base,
        renames: [{"TalesForge.Clock", "TalesForge.World.Clock"}]
      })

    assert problems[:grown] == []
  end

  test "an allowlist entry whose caller file moved is not a new entry" do
    base = [{"lib/costs.ex", "TalesForge.AI.Calls"}]
    moved = [{"lib/ops/admin/costs.ex", "TalesForge.AI.Calls"}]

    problems =
      Check.problems(%{
        areas: Check.parse_areas(@areas),
        references: @references,
        allowlist: moved,
        files: @files,
        base_allowlist: Moves.follow(base, %{"lib/costs.ex" => "lib/ops/admin/costs.ex"})
      })

    assert problems[:grown] == []
  end

  test "a new allowlist entry is accepted when its target was in no area on the base" do
    added = {"lib/app.ex", "TalesForge.World.Clock"}

    problems =
      Check.problems(%{
        areas: Check.parse_areas(@areas),
        references: @references,
        allowlist: @allowlist,
        files: @files,
        base_allowlist: @allowlist -- [added],
        unassigned_on_base: MapSet.new(["TalesForge.World.Clock"])
      })

    assert problems[:grown] == []
  end

  test "a new allowlist entry fails when its target was already in an area on the base" do
    added = {"lib/app.ex", "TalesForge.World.Clock"}

    problems =
      Check.problems(%{
        areas: Check.parse_areas(@areas),
        references: @references,
        allowlist: @allowlist,
        files: @files,
        base_allowlist: @allowlist -- [added],
        unassigned_on_base: MapSet.new(["TalesForge.World.Other"])
      })

    assert problems[:grown] == [added]
  end

  test "a pattern that matches no file fails" do
    areas = Check.parse_areas(@areas <> "files lib/missing/\n")

    problems =
      Check.problems(%{
        areas: areas,
        references: @references,
        allowlist: @allowlist,
        files: @files,
        base_allowlist: nil
      })

    assert problems[:unused] == ["[world] lib/missing/"]
  end

  test "the allowlist parser reads pairs and skips comments and reasons" do
    text = "# header\nlib/a.ex -> TalesForge.B  # reason\n\n"

    assert Check.parse_allowlist(text) == [{"lib/a.ex", "TalesForge.B"}]
  end
end
