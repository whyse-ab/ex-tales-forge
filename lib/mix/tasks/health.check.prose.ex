defmodule Mix.Tasks.Health.Check.Prose do
  @moduledoc """
  Counts the untestable prose lines of each `.ex` file under `lib/` and
  ratchets them down: an existing file cannot grow, a new file has 0.
  """

  @budget 3

  @doc false
  @spec collect(Path.t()) :: %{Path.t() => non_neg_integer()}
  def collect(dir \\ "lib") do
    Map.new(Path.wildcard("#{dir}/**/*.ex"), &{&1, &1 |> File.read!() |> count()})
  end

  @doc ~S"""
  The untestable prose lines in `source`.

      iex> alias Mix.Tasks.Health.Check.Prose
      iex> Prose.count("@moduledoc false\n# one\nx = 1 # two\ny = \"# not a comment\"\n")
      2
      iex> Prose.count("@moduledoc \"\"\"\na\nb\nc\nd\ne\n\"\"\"\n")
      2
      iex> Prose.count("@doc \"\"\"\nAdds.\n\"\"\"\ndef f, do: 1\n@doc false\ndef g, do: 2\n")
      3
  """
  @spec count(String.t()) :: non_neg_integer()
  def count(source) do
    {:ok, ast, comments} = Code.string_to_quoted_with_comments(source, token_metadata: true)

    eof =
      length(String.split(source, "
")) -
        if(String.ends_with?(source, "
"), do: 1, else: 0)

    {_, docs} = Macro.prewalk(ast, 0, &doc_lines(&1, &2, eof))
    docs + (comments |> Enum.map(& &1.line) |> Enum.uniq() |> length())
  end

  defp doc_lines({:@, meta, [{kind, _, [arg]}]} = node, acc, eof)
       when kind in [:doc, :moduledoc] do
    first = meta[:line]
    last = get_in(meta, [:end_of_expression, :line]) || eof
    {node, acc + doc_count(kind, text(arg), last - first + 1)}
  end

  defp doc_lines(node, acc, _eof), do: {node, acc}

  defp doc_count(_kind, nil, _span), do: 0
  defp doc_count(:moduledoc, text, _span), do: max(content_lines(text) - @budget, 0)
  defp doc_count(:doc, text, span), do: if(text =~ "iex>", do: 0, else: span)

  defp content_lines(text) do
    case String.trim(text) do
      "" -> 0
      trimmed -> trimmed |> String.split("\n") |> length()
    end
  end

  defp text(s) when is_binary(s), do: s
  defp text({:<<>>, _, parts}), do: Enum.map_join(parts, &part/1)

  defp text({sigil, _, [{:<<>>, _, parts}, _]}) when sigil in [:sigil_s, :sigil_S],
    do: Enum.map_join(parts, &part/1)

  defp text(_other), do: nil

  defp part(p) when is_binary(p), do: p
  defp part(_interpolation), do: ""

  @doc false
  @spec errors(map(), map(), [Path.t()]) :: [String.t()]
  def errors(baseline, current, new_files \\ []) do
    now = current["untestable_prose"] || %{}

    case baseline do
      %{"untestable_prose" => base} ->
        for {file, n} <- Enum.sort(now), n > Map.get(base, file, 0) do
          grew(file, n, base)
        end

      _old ->
        for file <- Enum.sort(new_files), n = Map.get(now, file, 0), n > 0, do: new_file(file, n)
    end
  end

  defp grew(file, n, base) do
    case Map.fetch(base, file) do
      {:ok, old} ->
        "#{file}: untestable prose lines rose from #{old} to #{n}; " <>
          "trim # comments, @doc prose or @moduledoc lines (docs/coding-standards.md)."

      :error ->
        new_file(file, n)
    end
  end

  defp new_file(file, n) do
    "#{file}: new lib/ file has #{n} untestable prose lines; a new file must have 0. " <>
      "Use a @moduledoc of 1-3 lines, @doc with iex> doctests, and no # comments."
  end

  @doc false
  @spec new_files(String.t()) :: [Path.t()]
  def new_files(ref) do
    {out, 0} = System.cmd("git", ["merge-base", ref, "HEAD"], stderr_to_stdout: true)
    base = String.trim(out)
    {listed, 0} = System.cmd("git", ["ls-tree", "-r", "--name-only", base, "--", "lib"])
    old = listed |> String.split("\n", trim: true) |> MapSet.new()
    "lib/**/*.ex" |> Path.wildcard() |> Enum.reject(&MapSet.member?(old, &1)) |> Enum.sort()
  end
end
