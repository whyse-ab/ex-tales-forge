defmodule Mix.Tasks.World.PlotDepthTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Mix.Tasks.World.PlotDepth

  setup do
    Mix.shell(Mix.Shell.IO)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  test "the table names the Tin Valley places and the summary" do
    out = capture_io(fn -> PlotDepth.run([]) end)

    assert out =~ "Valley Inn (valley_inn)"
    assert out =~ "Old mine tunnel (old_adit)"
    assert out =~ "enclosing"
    assert out =~ "shallow 0"
    assert out =~ "places "
  end

  test "--mermaid prints a graph with each place and its band" do
    out = capture_io(fn -> PlotDepth.run(["tin_valley", "--mermaid"]) end)

    assert out =~ "graph LR"
    assert out =~ ~s(valley_inn["Valley Inn)
    assert out =~ ~s|tin_valley_village["Tin Valley village (enclosing)"]|
    assert out =~ "Market Square"
  end

  test "an unknown adventure lists the available adventures" do
    assert capture_io(fn -> PlotDepth.run(["nowhere"]) end) =~ "tin_valley"
  end
end
