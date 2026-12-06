# Decides whether a normal-lane merge ships to production by itself (Fredrik,
# 2026-12-02): something to ship, and the package guard. Plain `elixir`, no
# deps or compile needed:
#
#   elixir .github/scripts/normal_lane.exs --sha <merge sha> --production <sha production runs>
#
# The rules are in TalesForge.DeployLanes.Normal (lib/), where Credo, Dialyzer
# and the tests cover them.
root = Path.expand("../..", __DIR__)
Code.require_file("lib/ex_tales_forge/deploy_lanes.ex", root)
Code.require_file("lib/ex_tales_forge/deploy_lanes/shell.ex", root)
Code.require_file("lib/ex_tales_forge/deploy_lanes/security.ex", root)
Code.require_file("lib/ex_tales_forge/deploy_lanes/normal.ex", root)
File.cd!(root)
TalesForge.DeployLanes.Normal.main(System.argv())
