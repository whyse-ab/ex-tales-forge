defmodule Mix.Tasks.Health.CheckTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Health.Check

  doctest Mix.Tasks.Health.Check.Params
  doctest Mix.Tasks.Health.Check.LiveViews
  doctest Mix.Tasks.Health.Check.Schemas
  doctest Mix.Tasks.Health.Check.Specs
  doctest Mix.Tasks.Health.Check.Renames

  @limits %{"cyclomatic_complexity" => 9, "abc_size" => 30}

  defp numbers(opts \\ []) do
    %{
      "limits" => Keyword.get(opts, :limits, @limits),
      "cycles" => %{"all" => Keyword.get(opts, :cycles, [cycle(~w(a b c))])},
      "web_references" =>
        Keyword.get(opts, :refs, [
          %{"from" => "lib/ex_tales_forge/a.ex", "to" => ["lib/ex_tales_forge_web/e.ex"]}
        ]),
      "complex_functions" =>
        Keyword.get(opts, :funs, [
          %{"function" => "A.f", "cyclomatic_complexity" => 12, "abc_size" => 40}
        ])
    }
  end

  defp cycle(members), do: %{"size" => length(members), "members" => members}

  test "the same numbers pass" do
    assert Check.check(numbers(), numbers()) == []
  end

  describe "cycles" do
    test "a smaller cycle passes, a bigger one fails" do
      assert Check.check(numbers(), numbers(cycles: [cycle(~w(a b))])) == []
      assert [msg] = Check.check(numbers(), numbers(cycles: [cycle(~w(a b c d))]))
      assert msg =~ "new or bigger"
    end

    test "a new cycle and a higher count fail" do
      errors = Check.check(numbers(), numbers(cycles: [cycle(~w(a b c)), cycle(~w(x y))]))
      assert Enum.any?(errors, &(&1 =~ "cycles: 2, baseline 1"))
      assert Enum.any?(errors, &(&1 =~ "x, y"))
    end
  end

  describe "web references" do
    test "a removed reference passes, a new one fails" do
      assert Check.check(numbers(), numbers(refs: [])) == []

      refs = [
        %{
          "from" => "lib/ex_tales_forge/a.ex",
          "to" => ["lib/ex_tales_forge_web/e.ex", "lib/ex_tales_forge_web/f.ex"]
        }
      ]

      assert [msg] = Check.check(numbers(), numbers(refs: refs))
      assert msg =~ "lib/ex_tales_forge/a.ex -> lib/ex_tales_forge_web/f.ex"
    end
  end

  describe "complex functions" do
    test "fixed or lower scores pass" do
      assert Check.check(numbers(), numbers(funs: [])) == []
      lower = [%{"function" => "A.f", "cyclomatic_complexity" => 10}]
      assert Check.check(numbers(), numbers(funs: lower)) == []
    end

    test "a score above its ceiling fails" do
      worse = [%{"function" => "A.f", "cyclomatic_complexity" => 12, "abc_size" => 41}]
      assert [msg] = Check.check(numbers(), numbers(funs: worse))
      assert msg =~ "abc_size 41, ceiling 40"
    end

    test "a baseline function going over a limit it was under fails" do
      base = numbers(funs: [%{"function" => "A.f", "abc_size" => 40}])

      assert [msg] =
               Check.check(
                 base,
                 numbers(
                   funs: [%{"function" => "A.f", "abc_size" => 40, "cyclomatic_complexity" => 10}]
                 )
               )

      assert msg =~ "cyclomatic_complexity 10, ceiling 9"
    end

    test "a new function over the limits fails" do
      funs = [
        %{"function" => "A.f", "cyclomatic_complexity" => 12, "abc_size" => 40},
        %{"function" => "B.g", "abc_size" => 31}
      ]

      assert [msg] = Check.check(numbers(), numbers(funs: funs))
      assert msg =~ "B.g"
    end
  end

  describe "functions with 4+ parameters" do
    defp wide(list) do
      funs = for {f, n} <- list, do: %{"function" => f, "file" => "lib/a.ex", "params" => n}
      Map.put(numbers(), "wide_functions", funs)
    end

    test "the same list or a shorter one passes" do
      base = wide([{"A.f/4", 4}, {"A.g/5", 5}])
      assert Check.check(base, base) == []
      assert Check.check(base, wide([{"A.f/4", 4}])) == []
    end

    test "a listed function that loses a parameter passes" do
      assert Check.check(wide([{"A.g/5", 5}]), wide([{"A.g/4", 4}])) == []
    end

    test "a new function with 4+ parameters fails" do
      assert [msg] = Check.check(wide([{"A.f/4", 4}]), wide([{"A.f/4", 4}, {"B.h/4", 4}]))
      assert msg =~ "new function with 4+ parameters: B.h/4"
    end

    test "a listed function that gains a parameter fails" do
      assert [msg] = Check.check(wide([{"A.f/4", 4}]), wide([{"A.f/5", 5}]))
      assert msg =~ "A.f/5: gained parameters, now 5"
    end

    test "a baseline from before the rule has nothing to compare with" do
      assert Check.check(numbers(), wide([{"A.f/4", 4}])) == []
    end
  end

  describe "public functions without @spec" do
    alias Mix.Tasks.Health.Check.Specs

    defp undocumented(list) do
      funs =
        for {f, missing} <- list,
            do: %{"function" => f, "file" => "lib/a.ex", "missing" => missing}

      Map.put(numbers(), "undocumented_functions", funs)
    end

    test "the same list or a shorter one passes" do
      base = undocumented([{"A.f/1", ["@spec"]}, {"A.g/0", ["@spec"]}])
      assert Check.check(base, base) == []
      assert Check.check(base, undocumented([{"A.f/1", ["@spec"]}])) == []
    end

    test "a new function without a spec fails and names the fix" do
      base = undocumented([{"A.f/1", ["@spec"]}])

      assert [msg] =
               Check.check(
                 base,
                 undocumented([{"A.f/1", ["@spec"]}, {"B.h/2", ["@spec"]}])
               )

      assert msg =~ "new public function without @spec: B.h/2 (lib/a.ex)"
      assert msg =~ "Add @spec"
    end

    test "a public function without @doc passes" do
      source = """
      defmodule A do
        @spec f(integer()) :: integer()
        def f(a), do: a
      end
      """

      assert Specs.missing(source, "lib/a.ex") == []
    end

    test "a base JSON with legacy @doc entries still enforces @spec" do
      base = undocumented([{"A.f/1", ["@doc"]}, {"A.g/0", ["@spec", "@doc"]}])

      assert Check.check(base, undocumented([{"A.g/0", ["@spec"]}])) == []

      assert [msg] =
               Check.check(base, undocumented([{"A.f/1", ["@spec"]}, {"A.g/0", ["@spec"]}]))

      assert msg =~ "without @spec: A.f/1"
    end

    test "a baseline from before the rule has nothing to compare with" do
      assert Check.check(numbers(), undocumented([{"A.f/1", ["@spec"]}])) == []
    end

    test "a spec on any clause, a when spec and an @impl callback" do
      source = """
      defmodule A do
        @moduledoc false
        @spec f(x) :: x when x: term()
        def f(x) when is_integer(x), do: x
        def f(x), do: x
        def g, do: 1
        defp h, do: 1
        @impl true
        def init(a), do: a
      end
      """

      assert Specs.missing(source, "lib/a.ex") == [
               %{"function" => "A.g/0", "file" => "lib/a.ex", "missing" => ["@spec"]}
             ]
    end
  end

  describe "renamed modules" do
    defp old_numbers(opts) do
      Map.merge(numbers(funs: opts[:funs] || []), %{
        "wide_functions" => opts[:wide] || [],
        "undocumented_functions" => opts[:undoc] || []
      })
    end

    @old %{"function" => "TalesForge.LLM.maybe_emit", "abc_size" => 33}
    @new %{"function" => "TalesForge.AI.LLM.maybe_emit", "abc_size" => 33}

    test "a moved function with the same scores is not new debt" do
      base =
        old_numbers(
          funs: [@old],
          undoc: [%{"function" => "TalesForge.AICalls.Tags.for_world/1", "missing" => ["@spec"]}],
          wide: [%{"function" => "TalesForge.IntentJev.Gate.run/4", "params" => 4}]
        )

      current =
        old_numbers(
          funs: [@new],
          undoc: [%{"function" => "TalesForge.AI.Calls.Tags.for_world/1", "missing" => ["@spec"]}],
          wide: [%{"function" => "TalesForge.AI.Jev.Gate.run/4", "params" => 4}]
        )

      assert Check.check(base, current) == []
    end

    test "a moved function that gets worse still fails" do
      assert [msg] =
               Check.check(
                 old_numbers(funs: [@old]),
                 old_numbers(funs: [%{@new | "abc_size" => 34}])
               )

      assert msg =~ "TalesForge.AI.LLM.maybe_emit: abc_size 34, ceiling 33"
    end

    test "new debt in a moved module still fails" do
      base = old_numbers(undoc: [%{"function" => "TalesForge.LLM.f/1", "missing" => ["@spec"]}])

      current =
        old_numbers(undoc: [%{"function" => "TalesForge.AI.LLM.g/1", "missing" => ["@spec"]}])

      assert [msg] = Check.check(base, current)
      assert msg =~ "TalesForge.AI.LLM.g/1"
    end
  end

  describe "LiveView -> LiveView references" do
    defp live(refs), do: Map.put(numbers(), "live_view_references", refs)

    test "a new reference fails, a listed or removed one passes" do
      base = live([%{"from" => "lib/a_live.ex", "to" => ["lib/b_live.ex"]}])
      assert Check.check(base, base) == []
      assert Check.check(base, live([])) == []

      assert [msg] =
               Check.check(base, live([%{"from" => "lib/a_live.ex", "to" => ["lib/c_live.ex"]}]))

      assert msg =~ "new LiveView -> LiveView reference: lib/a_live.ex -> lib/c_live.ex"
    end

    test "a baseline from before the rule has nothing to compare with" do
      assert Check.check(numbers(), live([%{"from" => "a", "to" => ["b"]}])) == []
    end
  end

  describe "Credo limits" do
    test "the same or lower limits pass, a raised one fails" do
      assert Check.limit_errors(numbers(), @limits) == []
      assert Check.limit_errors(numbers(), %{@limits | "abc_size" => 20}) == []

      assert ["limit abc_size raised to 50"] =
               Check.limit_errors(numbers(), %{@limits | "abc_size" => 50})
    end
  end

  describe "parsing" do
    test "xref cycles" do
      out = """
      2 cycles found. Showing them in decreasing size:

      Cycle of length 3:

          lib/b.ex (compile)
          lib/a.ex
          lib/c.ex (export)

      Cycle of length 2:

          lib/x.ex
          lib/y.ex
      """

      assert Check.parse_cycles(out) == [
               cycle(~w(lib/a.ex lib/b.ex lib/c.ex)),
               cycle(~w(lib/x.ex lib/y.ex))
             ]
    end

    test "a cycle through an Ecto association edge does not count" do
      out = """
      Cycle of length 2:

          lib/idea.ex
          lib/vote.ex

      Cycle of length 2:

          lib/board.ex
          lib/worker.ex
      """

      assoc = MapSet.new([{"lib/vote.ex", "lib/idea.ex"}])
      assert Check.parse_cycles(out, assoc) == [cycle(~w(lib/board.ex lib/worker.ex))]
    end

    test "association edges: only schemas whose other refs are association targets" do
      dir = Path.join(System.tmp_dir!(), "assoc-#{System.unique_integer([:positive])}")
      File.mkdir_p!(dir)

      files = %{
        "idea.ex" => """
        defmodule T.Idea do
          use Ecto.Schema
          alias T.{Vote, Board}
          schema "ideas" do
            has_many :votes, Vote
          end
          def board, do: Board.name()
        end
        """,
        "vote.ex" => """
        defmodule T.Vote do
          use Ecto.Schema
          schema "votes" do
            belongs_to :idea, T.Idea
          end
        end
        """,
        "tally.ex" => """
        defmodule T.Tally do
          use Ecto.Schema
          schema "tallies" do
            belongs_to :idea, T.Idea
          end
          def new, do: %T.Idea{}
        end
        """,
        "board.ex" => "defmodule T.Board do\n  def name, do: :b\nend\n"
      }

      for {name, src} <- files, do: File.write!(Path.join(dir, name), src)
      on_exit(fn -> File.rm_rf!(dir) end)

      assert Mix.Tasks.Health.Check.Schemas.edges(dir) ==
               MapSet.new([
                 {Path.join(dir, "idea.ex"), Path.join(dir, "vote.ex")},
                 {Path.join(dir, "vote.ex"), Path.join(dir, "idea.ex")}
               ])
    end

    test "xref plain graph keeps only domain -> web references" do
      out = """
      lib/ex_tales_forge/a.ex
      |-- lib/ex_tales_forge/b.ex
      |-- lib/ex_tales_forge_web/e.ex (compile)
      `-- lib/ex_tales_forge_web/d.ex
      lib/ex_tales_forge_web/e.ex
      `-- lib/ex_tales_forge/a.ex
      """

      assert Check.parse_web_references(out) == [
               %{
                 "from" => "lib/ex_tales_forge/a.ex",
                 "to" => ["lib/ex_tales_forge_web/d.ex", "lib/ex_tales_forge_web/e.ex"]
               }
             ]
    end

    test "application.ex -> the web children it starts does not count; other files do" do
      out = """
      lib/ex_tales_forge/application.ex
      |-- lib/ex_tales_forge_web/endpoint.ex (compile)
      |-- lib/ex_tales_forge_web/presence.ex
      |-- lib/ex_tales_forge_web/telemetry.ex
      `-- lib/ex_tales_forge_web/other.ex
      lib/ex_tales_forge/ops/admin/online.ex
      `-- lib/ex_tales_forge_web/presence.ex
      """

      assert Check.parse_web_references(out) == [
               %{
                 "from" => "lib/ex_tales_forge/application.ex",
                 "to" => ["lib/ex_tales_forge_web/other.ex"]
               },
               %{
                 "from" => "lib/ex_tales_forge/ops/admin/online.ex",
                 "to" => ["lib/ex_tales_forge_web/presence.ex"]
               }
             ]
    end

    test "credo issues, one entry per function with its highest scores" do
      issues = [
        %{
          "scope" => "A.f",
          "filename" => "lib/a.ex",
          "check" => "Credo.Check.Refactor.ABCSize",
          "message" => "Function is too complex (ABC size is 35, max is 30)."
        },
        %{
          "scope" => "A.f",
          "filename" => "lib/a.ex",
          "check" => "Credo.Check.Refactor.ABCSize",
          "message" => "Function is too complex (ABC size is 37, max is 30)."
        },
        %{
          "scope" => "A.f",
          "filename" => "lib/a.ex",
          "check" => "Credo.Check.Refactor.CyclomaticComplexity",
          "message" => "Function is too complex (cyclomatic complexity is 11, max is 9)."
        }
      ]

      assert Check.parse_credo(issues) == [
               %{
                 "function" => "A.f",
                 "file" => "lib/a.ex",
                 "abc_size" => 37,
                 "cyclomatic_complexity" => 11
               }
             ]
    end
  end
end
