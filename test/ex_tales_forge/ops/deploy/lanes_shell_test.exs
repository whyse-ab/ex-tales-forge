defmodule TalesForge.Ops.Deploy.Lanes.ShellTest do
  use ExUnit.Case, async: false

  alias TalesForge.Ops.Deploy.Lanes.Shell

  doctest TalesForge.Ops.Deploy.Lanes.Shell

  @var "DEPLOY_LANES_SHELL_TEST_OUTPUT"

  setup do
    on_exit(fn -> System.delete_env(@var) end)
  end

  @tag :tmp_dir
  test "append_env/2 appends to the file the variable names", %{tmp_dir: dir} do
    path = Path.join(dir, "out")
    System.put_env(@var, path)

    assert Shell.append_env(@var, "a=1\n") == :ok
    assert Shell.append_env(@var, "b=2\n") == :ok
    assert File.read!(path) == "a=1\nb=2\n"
  end

  test "append_env/2 does nothing when the variable is unset or empty" do
    System.delete_env(@var)
    assert Shell.append_env(@var, "x") == :ok
    System.put_env(@var, "")
    assert Shell.append_env(@var, "x") == :ok
  end

  test "git/1 returns the output and exit status" do
    assert {out, 0} = Shell.git(["rev-parse", "--is-inside-work-tree"])
    assert String.trim(out) == "true"
    assert {_, status} = Shell.git(["no-such-command"])
    assert status != 0
  end
end
