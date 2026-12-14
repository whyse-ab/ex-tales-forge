defmodule TalesForge.CodingStandardsTest do
  @moduledoc """
  Coding standards (docs/coding-standards.md): every public
  function of the backfilled modules has a `@doc` (or `@doc false` when it is
  internal). Add a module here once it is backfilled; Credo's
  `Readability.Specs` check covers the same files for `@spec` (`.credo.exs`).

  Admin modules (the `[admin]` list in `.github/deploy-lanes.txt`: costs,
  costs, playtest admin, `/team`) are not listed: they get lighter gates, format
  and tests only (decision 2026-10-09 "A fast deploy lane for admin work").
  """
  use ExUnit.Case, async: true

  @documented [
    TalesForge.AI.LLM,
    Mix.Tasks.Docs.CheckLinks,
    TalesForge.Game.Processor,
    TalesForge.Game.Context,
    TalesForge.Game.Intent,
    TalesForge.Game.Rules.Movement,
    TalesForge.AI.Prompt.Files,
    TalesForge.Characters.Reactions,
    TalesForge.Game.Checks.Gestures,
    TalesForge.Game.Checks.Gestures.Forms,
    TalesForge.Game.Rules.Mechanics,
    TalesForge.Game.Rules.Progression,
    TalesForge.Game.Rules.Train,
    TalesForge.Game.Checks.PremiseCheck,
    TalesForge.World,
    TalesForge.World.Agent,
    TalesForge.World.Extract,
    TalesForge.World.Prices,
    TalesForge.World.Features,
    TalesForgeWeb.TimeAgo,
    TalesForge.Ops.Admin.AppRole,
    TalesForge.Ops.Deploy.Lanes,
    TalesForge.Ops.Deploy.Lanes.CLI,
    Mix.Tasks.Deploy.CheckBoundaries,
    TalesForge.Characters.Roster,
    TalesForge.Characters.Seeding,
    TalesForge.Characters.Initiative,
    TalesForge.Characters.People,
    TalesForge.Characters.Memory.Rows,
    TalesForge.Ops.Admin,
    TalesForge.Game.Rules.Coerce
  ]

  for module <- @documented do
    test "#{inspect(module)} documents the module and every public function" do
      assert {:docs_v1, _, :elixir, _, moduledoc, _, entries} = Code.fetch_docs(unquote(module))
      refute moduledoc == :none, "#{inspect(unquote(module))} has no @moduledoc"

      undocumented =
        for {{kind, name, arity}, _, _, :none, _} <- entries,
            kind in [:function, :macro],
            do: "#{name}/#{arity}"

      assert undocumented == [],
             "#{inspect(unquote(module))}: add @doc (or @doc false) to #{Enum.join(undocumented, ", ")}"
    end
  end
end
