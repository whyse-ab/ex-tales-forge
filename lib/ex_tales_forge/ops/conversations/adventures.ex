defmodule TalesForge.Ops.Conversations.Adventures do
  @moduledoc false

  @spec list() :: [%{id: String.t(), title: String.t()}]
  def list do
    root()
    |> File.ls!()
    |> Enum.flat_map(fn id ->
      case frontmatter(Path.join([root(), id, "adventure.md"])) do
        {%{"title" => title}, _body} -> [%{id: id, title: title}]
        _ -> []
      end
    end)
    |> Enum.sort_by(& &1.title)
  end

  @spec known?(term()) :: boolean()
  def known?(id), do: Enum.any?(list(), &(&1.id == id))

  @spec characters(String.t()) :: [%{id: String.t(), name: String.t(), data: map()}]
  def characters(id) do
    dir = Path.join(root(), id)

    npcs = merge_npcs(Path.join(dir, "npcs"))
    players = dir |> Path.join("characters/*.json") |> Path.wildcard() |> Enum.map(&read_json/1)

    (npcs ++ players)
    |> Enum.map(fn data ->
      id = data["id"]
      %{id: id, name: data["name"] || id, data: data}
    end)
    |> Enum.uniq_by(& &1.id)
    |> Enum.sort_by(& &1.name)
  end

  @spec start_place(String.t()) :: map()
  def start_place(id) do
    dir = Path.join(root(), id)
    {fm, _body} = frontmatter(Path.join(dir, "adventure.md")) || {%{}, ""}
    place_id = fm["starting_location_id"]

    place =
      dir
      |> Path.join("world/*.md")
      |> Path.wildcard()
      |> Enum.find_value(%{}, fn path ->
        case frontmatter(path) do
          {%{"id" => ^place_id} = place, body} ->
            Map.put_new(place, "blurb", place["appearance"] || first_paragraph(body))

          _ ->
            nil
        end
      end)

    %{"id" => place_id, "name" => place["name"] || place_id, "blurb" => place["blurb"]}
  end

  @spec first_concern(map()) :: String.t() | nil
  def first_concern(%{"concerns" => [%{"text" => text} | _]}), do: text
  def first_concern(_data), do: nil

  defp root, do: Path.join(:code.priv_dir(:ex_tales_forge), "adventures")

  defp merge_npcs(dir) do
    markdown =
      dir
      |> Path.join("*.md")
      |> Path.wildcard()
      |> Enum.map(&read_markdown/1)

    json = dir |> Path.join("*.json") |> Path.wildcard() |> Enum.map(&read_json/1)
    merge_json(markdown, json)
  end

  defp merge_json(markdown, json) do
    json_by_id = Map.new(json, &{&1["id"], &1})
    md_ids = MapSet.new(markdown, & &1["id"])

    Enum.map(markdown, &Map.merge(&1, Map.get(json_by_id, &1["id"], %{}))) ++
      Enum.reject(json, &MapSet.member?(md_ids, &1["id"]))
  end

  defp read_markdown(path) do
    {fm, body} = frontmatter(path) || {%{}, ""}
    id = fm["id"] || Path.basename(path, ".md")

    fm
    |> Map.put("id", id)
    |> Map.put_new("name", id)
    |> put_section(body, {"Appearance", "appearance"})
    |> put_section(body, {"Personality", "personality"})
    |> put_section(body, {"Backstory", "backstory"})
  end

  defp put_section(data, body, {heading, key}) do
    text = section(body, heading)
    if text, do: Map.put_new(data, key, text), else: data
  end

  defp section(body, heading) do
    case Regex.run(~r/^## #{heading}\s*\n(.*?)(?=\n## |\z)/ms, body) do
      [_, text] -> String.trim(text)
      _ -> nil
    end
  end

  defp plain_keys(yaml) do
    yaml
    |> String.split(~r/\r?\n/)
    |> Enum.flat_map(&plain_key/1)
    |> Map.new()
  end

  defp plain_key(line) do
    case Regex.run(~r/^([a-z_]+):\s*(.+?)\s*$/, line) do
      [_, key, value] -> [{key, String.trim(value, ~s("))}]
      _ -> []
    end
  end

  defp read_json(path), do: path |> File.read!() |> Jason.decode!()

  defp frontmatter(path) do
    with {:ok, text} <- File.read(path),
         [_, yaml, body] <-
           Regex.run(~r/\A\s*---\s*\n(.*?)\n---\s*\n(.*)/s, text) do
      fm = plain_keys(yaml)

      {fm, body}
    else
      _ -> nil
    end
  end

  defp first_paragraph(body) do
    body |> String.trim() |> String.split(~r/\n\s*\n/, parts: 2) |> hd() |> String.trim()
  end
end
