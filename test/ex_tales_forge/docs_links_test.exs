defmodule TalesForge.DocsLinksTest do
  @moduledoc """
  Every relative Markdown link in a tracked `*.md` file points at a file in
  the repository. A link such as `[x](docs/a.md#part)` also needs a heading
  whose GitHub slug is `part`. External links are skipped.
  """
  use ExUnit.Case, async: true

  @link ~r/(?<!\!)\[[^\]]*\]\(<?([^)\s>]+)>?(?:\s+"[^"]*")?\)/
  @fence ~r/^\s*(```|~~~)/

  test "relative Markdown links resolve" do
    broken =
      for file <- tracked_markdown(),
          {target, line} <- links(file),
          reason = problem(file, target),
          do: "#{file}:#{line} -> #{target} (#{reason})"

    assert broken == [], "Broken Markdown links:\n" <> Enum.join(broken, "\n")
  end

  defp tracked_markdown do
    {out, 0} = System.cmd("git", ["ls-files", "*.md"])
    out |> String.split("\n", trim: true) |> Enum.filter(&File.regular?/1)
  end

  defp links(file) do
    file
    |> File.read!()
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.map_reduce(false, fn {text, n}, in_fence ->
      in_fence = if Regex.match?(@fence, text), do: not in_fence, else: in_fence
      found = if(in_fence, do: [], else: for([_, t] <- Regex.scan(@link, text), do: {t, n}))
      {found, in_fence}
    end)
    |> elem(0)
    |> List.flatten()
  end

  defp problem(file, target) do
    cond do
      Regex.match?(~r/^[a-z][a-z0-9+.-]*:/i, target) -> nil
      String.starts_with?(target, "/") -> nil
      true -> check(file, URI.decode(target))
    end
  end

  defp check(file, target) do
    {path, anchor} =
      case String.split(target, "#", parts: 2) do
        [p, a] -> {p, a}
        [p] -> {p, nil}
      end

    dest =
      if path == "", do: file, else: file |> Path.dirname() |> Path.join(path) |> Path.expand()

    dest = Path.relative_to(dest, File.cwd!())

    cond do
      File.dir?(dest) -> nil
      not File.regular?(dest) -> "no such file"
      anchor in [nil, ""] -> nil
      Path.extname(dest) != ".md" -> nil
      anchor in slugs(dest) -> nil
      true -> "no heading ##{anchor}"
    end
  end

  defp slugs(file) do
    for "#" <> _ = line <- String.split(File.read!(file), "\n") do
      line
      |> String.trim_leading("#")
      |> String.trim()
      |> String.downcase()
      |> String.replace(~r/[^\p{L}\p{N}\s_-]/u, "")
      |> String.replace(" ", "-")
    end
  end
end
