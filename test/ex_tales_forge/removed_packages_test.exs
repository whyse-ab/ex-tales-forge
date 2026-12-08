defmodule TalesForge.RemovedPackagesTest do
  @moduledoc """
  Packages the project removed on purpose stay removed (AGENTS.md rule: plain
  Ecto + Repo). Ash left in PR #47; `jido_ai` was dropped with it.
  """
  use ExUnit.Case, async: true

  @removed ~w(ash ash_postgres ash_phoenix ash_ai jido_ai)

  @fix "Do not add it back. If the project needs it again, record the decision in " <>
         "docs/decisions.md first, then remove the name from @removed in this test."

  test "mix.exs does not depend on a removed package" do
    deps = for dep <- Mix.Project.config()[:deps], do: Atom.to_string(elem(dep, 0))

    found = Enum.filter(deps, &(&1 in @removed))

    assert found == [], "mix.exs depends on removed package #{Enum.join(found, ", ")}. " <> @fix
  end

  test "mix.lock does not lock a removed package" do
    locked =
      for [_, name] <- Regex.scan(~r/^\s*"([a-z_0-9]+)":/m, File.read!("mix.lock")),
          name in @removed,
          do: name

    assert locked == [], "mix.lock locks removed package #{Enum.join(locked, ", ")}. " <> @fix
  end
end
