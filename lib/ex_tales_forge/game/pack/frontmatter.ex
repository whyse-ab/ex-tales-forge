defmodule TalesForge.Game.Pack.Frontmatter do
  @moduledoc """
  Reads the Markdown files of an adventure pack: an optional `---` block of
  flat `key: value` lines at the top, then the body.

  The block is not full YAML. It knows scalars (`true`/`false`, integers
  and strings), inline lists (`[a, "b"]`) and block lists (a
  `key:` line followed by `- item` lines). Comments (`#`) and lines it does
  not understand are skipped. It is shared by `TalesForge.Game.Pack`,
  `TalesForge.Game.Adventures` and `TalesForge.Game.Prologue`.
  """

  @block ~r/\A\s*---\s*\n(.*?)\n---\s*\n(.*)/s
  @key_value ~r/^([A-Za-z0-9_]+):\s*(.*)$/

  @doc "The frontmatter map (string keys) and the trimmed body of a file."
  @spec read!(Path.t()) :: {map(), String.t()}
  def read!(path), do: path |> File.read!() |> parse()

  @doc "`read!/1` for a string. Without a `---` block the map is empty."
  @spec parse(String.t()) :: {map(), String.t()}
  def parse(content) do
    case Regex.run(@block, content, capture: :all_but_first) do
      [yaml, body] -> {parse_yaml(yaml), String.trim(body)}
      _ -> {%{}, String.trim(content)}
    end
  end

  defp parse_yaml(yaml) do
    yaml
    |> String.split(~r/\r?\n/)
    |> Enum.reduce({%{}, nil}, fn line, {acc, list_key} ->
      parse_line(String.trim(line), acc, list_key)
    end)
    |> elem(0)
  end

  defp parse_line("", acc, list_key), do: {acc, list_key}
  defp parse_line("#" <> _, acc, list_key), do: {acc, list_key}

  defp parse_line("- " <> rest, acc, list_key) when is_binary(list_key),
    do: {Map.update!(acc, list_key, &(&1 ++ [scalar(rest)])), list_key}

  defp parse_line(trimmed, acc, list_key),
    do: @key_value |> Regex.run(trimmed, capture: :all_but_first) |> put_entry(acc, list_key)

  # `key:` opens a block list; `key: value` sets a scalar and closes any list.
  defp put_entry([key, ""], acc, _list_key), do: {Map.put(acc, key, []), key}
  defp put_entry([key, value], acc, _list_key), do: {Map.put(acc, key, scalar(value)), nil}
  defp put_entry(nil, acc, list_key), do: {acc, list_key}

  defp scalar(val) do
    cond do
      String.match?(val, ~r/^\[.*\]$/) -> inline_list(val)
      String.match?(val, ~r/^true$/i) -> true
      String.match?(val, ~r/^false$/i) -> false
      String.match?(val, ~r/^-?\d+$/) -> String.to_integer(val)
      true -> String.trim(val, "\"'")
    end
  end

  # `[a, "b"]` as a list of strings.
  defp inline_list(val) do
    val
    |> String.trim_leading("[")
    |> String.trim_trailing("]")
    |> String.split(~r/\s*,\s*/)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&String.trim(&1, "\"'"))
  end
end
