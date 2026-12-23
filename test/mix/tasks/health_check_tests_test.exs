defmodule Mix.Tasks.Health.Check.TestsTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Health.Check.Tests

  doctest Tests

  @path "test/a_test.exs"
  @async "defmodule ATest do\n  use ExUnit.Case, async: true\nend\n"
  @sync "defmodule ATest do\n  use ExUnit.Case, async: false\nend\n"
  @default "defmodule ATest do\n  use TalesForge.DataCase\nend\n"

  defp errors(base, pr), do: Tests.errors(%{@path => base}, %{@path => pr})

  defp with_sleeps(n) do
    calls = String.duplicate("    Process.sleep(1)\n", n)
    "defmodule ATest do\n  use ExUnit.Case, async: true\n  test \"t\" do\n#{calls}  end\nend\n"
  end

  describe "async: false" do
    test "an unchanged async: false file at the base passes (grandfathered)" do
      assert errors(@sync, @sync) == []
      assert errors(@default, @default) == []
    end

    test "a new async: false file without a reason fails" do
      assert [msg] = errors(nil, @sync)
      assert msg =~ "test/a_test.exs: new async: false"
    end

    test "a new file with no async option fails (ExUnit default is false)" do
      assert [_] = errors(nil, @default)
    end

    test "a switch from async: true to async: false without a reason fails" do
      assert [_] = errors(@async, @sync)
    end

    test "a reason comment directly above the use line passes" do
      pr =
        "defmodule ATest do\n  # async: false - sets Application env\n  use ExUnit.Case, async: false\nend\n"

      assert errors(nil, pr) == []
      assert errors(@async, pr) == []
    end

    test "a reason comment on the use line passes" do
      pr =
        "defmodule ATest do\n  use ExUnit.Case, async: false # async: false - named process\nend\n"

      assert errors(@async, pr) == []
    end

    test "a comment without a reason fails" do
      pr = "defmodule ATest do\n  # async: false -\n  use ExUnit.Case, async: false\nend\n"
      assert [_] = errors(nil, pr)
    end

    test "a new async: true file and a deleted file pass" do
      assert errors(nil, @async) == []
      assert errors(@sync, nil) == []
    end
  end

  describe "Process.sleep" do
    test "a new Process.sleep fails" do
      assert [msg] = errors(nil, with_sleeps(1))
      assert msg =~ "rose from 0 to 1"
    end

    test "a higher count in an existing file fails" do
      assert [_] = errors(with_sleeps(1), with_sleeps(2))
    end

    test "the same or a lower count passes" do
      assert errors(with_sleeps(2), with_sleeps(2)) == []
      assert errors(with_sleeps(2), with_sleeps(1)) == []
    end

    test "comments and strings do not count" do
      pr =
        "defmodule ATest do\n  use ExUnit.Case, async: true\n  # Process.sleep(1)\n  @doc \"Process.sleep(1)\"\nend\n"

      assert errors(nil, pr) == []
    end
  end
end
