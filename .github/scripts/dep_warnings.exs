# Lists dependency compile warnings in the job summary (CI "Dependency
# warnings"). Plain `elixir`, no deps or compile needed:
#
#   elixir .github/scripts/dep_warnings.exs deps-compile.log .github/dep-warnings-known.txt
#
# The logic is in TalesForge.Ops.Deploy.DepWarnings (lib/), where Credo, Dialyzer and the
# tests cover it.
root = Path.expand("../..", __DIR__)
Code.require_file("lib/ex_tales_forge/ops/deploy/dep_warnings.ex", root)
TalesForge.Ops.Deploy.DepWarnings.main(System.argv())
