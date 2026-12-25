defmodule Mix.Tasks.Health.Check.ProseTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Health.Check.Prose

  doctest Prose

  describe "count/1" do
    test "a 1-3 line @moduledoc and @moduledoc false count as 0" do
      assert Prose.count(~S|@moduledoc "One line."|) == 0
      assert Prose.count(~S|@moduledoc """
One.
Two.
Three.
"""|) == 0
      assert Prose.count("@moduledoc false") == 0
    end

    test "a @moduledoc over 3 content lines counts the excess lines" do
      assert Prose.count(~S|@moduledoc """
One.
Two.
Three.
Four.
"""|) == 1
      assert Prose.count(~S|@moduledoc """
1
2
3
4
5
6
"""|) == 3
    end

    test "a @doc with an iex> doctest and @doc false count as 0" do
      assert Prose.count(~S|@doc """
Adds one.

    iex> add(1)
    2
"""
def add(a), do: a + 1|) == 0
      assert Prose.count(~S|@doc ~S"""
    iex> 1
"""
def f, do: 1|) == 0
      assert Prose.count("@doc false\ndef f, do: 1") == 0
    end

    test "a prose-only @doc counts its lines" do
      assert Prose.count(~S|@doc "Adds one."|) == 1
      assert Prose.count(~S|@doc """
Adds one.
Returns a sum.
"""|) == 4
    end

    test "# comment lines count, but # inside strings and sigils does not" do
      source = ~S'''
      # top
      def f do
        a = "# no"
        b = ~s"""
        # no
        """
        c = ~S|# no|
        {a, b, c} # tail
      end
      '''

      assert Prose.count(source) == 2
    end

    test "a # comment inside interpolation counts" do
      assert Prose.count(~S|"#{
        # yes
        1
      }"|) == 1
    end
  end

  describe "errors/3" do
    defp prose(map), do: %{"untestable_prose" => map}

    test "an existing file at or below its base passes" do
      base = prose(%{"lib/a.ex" => 5, "lib/b.ex" => 0})
      assert Prose.errors(base, prose(%{"lib/a.ex" => 5, "lib/b.ex" => 0})) == []
      assert Prose.errors(base, prose(%{"lib/a.ex" => 2, "lib/b.ex" => 0})) == []
    end

    test "an existing file above its base fails" do
      assert [msg] = Prose.errors(prose(%{"lib/a.ex" => 5}), prose(%{"lib/a.ex" => 6}))
      assert msg =~ "lib/a.ex: untestable prose lines rose from 5 to 6"
    end

    test "a new file with untestable prose fails, one with 0 passes" do
      base = prose(%{"lib/a.ex" => 5})
      assert [msg] = Prose.errors(base, prose(%{"lib/a.ex" => 5, "lib/new.ex" => 1}))
      assert msg =~ "lib/new.ex: new lib/ file has 1 untestable prose lines"
      assert Prose.errors(base, prose(%{"lib/a.ex" => 5, "lib/new.ex" => 0})) == []
    end

    test "a base JSON without the key does not crash and checks only new files" do
      current = prose(%{"lib/old.ex" => 40, "lib/new.ex" => 2, "lib/clean.ex" => 0})
      assert Prose.errors(%{}, current) == []
      assert [msg] = Prose.errors(%{}, current, ["lib/new.ex", "lib/clean.ex"])
      assert msg =~ "lib/new.ex: new lib/ file"
    end
  end
end
