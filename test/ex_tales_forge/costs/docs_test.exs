defmodule TalesForge.Ops.Admin.Costs.DocsTest do
  @moduledoc """
  Coding standards for the costs modules (ex-tales-forge
  docs/coding-standards.md): a `@moduledoc` and a `@doc` on every public
  function. `@spec`s are checked by Credo (`Readability.Specs`, `.credo.exs`).
  """
  use ExUnit.Case, async: true

  for module <- [
        TalesForge.Ops.Admin.Costs,
        TalesForge.Ops.Admin.Costs.Peer,
        TalesForge.Ops.Admin.Costs.PlaytestRuns,
        TalesForgeWeb.CostsPeerController
      ] do
    test "#{inspect(module)} documents the module and every public function" do
      assert {:docs_v1, _, :elixir, _, moduledoc, _, entries} = Code.fetch_docs(unquote(module))
      refute moduledoc == :none

      undocumented =
        for {{kind, name, arity}, _, _, :none, _} <- entries,
            kind in [:function, :macro],
            do: "#{name}/#{arity}"

      assert undocumented == []
    end
  end
end
