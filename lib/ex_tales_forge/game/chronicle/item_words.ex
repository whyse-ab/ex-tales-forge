defmodule TalesForge.Game.Chronicle.ItemWords do
  @moduledoc """
  Normalized item and container word matching for `/pick up` and free-text
  item slots (#1172). Pure.
  """

  alias TalesForge.Game.Chronicle.Containers

  @stopwords ~w(a an the my of and in on to for with)

  @doc """
  The id in `ids` whose name or id matches `word`, or nil. Matches exact id
  or name first (case-insensitive, with hyphens, underscores and leading
  articles normalized), then a unique whole-word phrase match.
  """
  @spec resolve([Containers.row()], [String.t()], String.t()) :: String.t() | nil
  def resolve(rows, ids, word) when is_binary(word) do
    target = normalize(word)

    if target == "" do
      nil
    else
      names = name_map(rows)
      exact_match(names, ids, {word, target}) || unique_phrase_match(names, ids, target)
    end
  end

  @doc """
  All ids in `ids` whose name or id contains `word` as whole words, or its
  singular form when `word` is plural and has no direct match.
  """
  @spec matching([Containers.row()], [String.t()], String.t()) :: [String.t()]
  def matching(rows, ids, word) when is_binary(word) do
    target = word |> normalize() |> strip_quantifier()
    names = name_map(rows)

    cond do
      target == "" or target in @stopwords ->
        []

      (direct = phrase_matches(names, ids, target)) != [] ->
        direct

      true ->
        singular_matches(names, ids, target)
    end
  end

  @doc "True when `id` or `name` matches normalized `word` by exact or whole-word phrase."
  @spec matches_entry?(String.t(), String.t(), String.t()) :: boolean()
  def matches_entry?(id, name, word) do
    target = normalize(word)
    norm_id = normalize(id)
    norm_name = normalize(name)
    target != "" and (target in [norm_id, norm_name] or phrase_in?(norm_name, target))
  end

  @doc "Normalizes a word or phrase for item matching."
  @spec normalize(String.t()) :: String.t()
  def normalize(word) do
    word
    |> String.downcase()
    |> String.replace(~r/[-_]+/, " ")
    |> String.replace(~r/[^\p{L}\p{N}'\s]/u, " ")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
    |> strip_article()
  end

  @doc """
  Adjusts the filled argument list of a `/pick up` command from free text:
  fills a missing item from `text` when it names a visible item or container,
  or widens a single picked pin to a plural group ("grab the pins") (#1172).
  """
  @spec adjust_pick_up({[Containers.row()], String.t(), String.t()}, map(), [{map(), term()}]) ::
          [{map(), term()}]
  def adjust_pick_up({rows, actor, text}, %{verb: "/pick up", args: [arg]}, []) do
    seen = Containers.visible(rows, actor)

    case pick_up_target(rows, seen, text) do
      nil -> []
      target -> [{arg, target}]
    end
  end

  def adjust_pick_up({rows, actor, text}, %{verb: "/pick up"}, [{arg, chosen}])
      when is_binary(chosen) do
    seen = Containers.visible(rows, actor)
    [{arg, widen_plural(rows, seen, {text, chosen})}]
  end

  def adjust_pick_up(_ctx, _grammar, filled), do: filled

  @doc "Extracts the visible item/container phrase from a free-text pickup line, or nil."
  @spec pick_up_target([Containers.row()], map(), String.t()) :: String.t() | nil
  def pick_up_target(rows, seen, text) do
    with phrase when is_binary(phrase) <- extract_phrase(text),
         true <- matches_visible?(rows, seen, phrase) do
      phrase
    else
      _other -> nil
    end
  end

  @doc """
  When `text` asks for a plural group ("grab the pins") matching two or more
  visible items including `chosen`, returns the plural phrase; else `chosen`.
  """
  @spec widen_plural([Containers.row()], map(), {String.t(), String.t()}) :: String.t()
  def widen_plural(rows, seen, {text, chosen}) do
    chosen_id = resolve(rows, seen.items, chosen)

    case extract_phrase(text) do
      nil ->
        chosen

      phrase ->
        matches = matching(rows, seen.items, phrase)
        if length(matches) > 1 and chosen_id in matches, do: phrase, else: chosen
    end
  end

  defp matches_visible?(rows, seen, phrase) do
    resolve(rows, seen.containers, phrase) != nil or
      resolve(rows, seen.items, phrase) != nil or
      matching(rows, seen.items, phrase) != []
  end

  defp extract_phrase(text) do
    case Regex.run(~r/\b(?:pick\s+up|take|grab|pocket|collect|snatch|gather)\s+(.+)/iu, text) do
      [_, rest] ->
        rest
        |> String.split(~r/\s+(?:from|off|out\s+of|into|in|and|then)\b|[,.;!?]/iu, parts: 2)
        |> hd()
        |> String.trim()
        |> blank_to_nil()

      _none ->
        nil
    end
  end

  defp blank_to_nil(""), do: nil
  defp blank_to_nil(phrase), do: phrase

  defp name_map(rows) do
    Map.new(Containers.things(rows), fn {id, thing} -> {id, thing["name"] || id} end)
  end

  defp exact_match(names, ids, {word, target}) do
    down = String.downcase(word)

    Enum.find(ids, fn id ->
      item_name = Map.get(names, id, id)

      word == id or down == String.downcase(item_name) or
        target == normalize(id) or target == normalize(item_name)
    end)
  end

  defp unique_phrase_match(_names, _ids, target) when target in @stopwords, do: nil

  defp unique_phrase_match(names, ids, target) do
    case phrase_matches(names, ids, target) do
      [id] -> id
      _other -> nil
    end
  end

  defp phrase_matches(names, ids, target) do
    Enum.filter(ids, fn id ->
      item_name = Map.get(names, id, id)
      phrase_in?(normalize(item_name), target) or phrase_in?(normalize(id), target)
    end)
  end

  defp singular_matches(names, ids, target) do
    target
    |> singular_forms()
    |> Enum.find_value([], fn form ->
      case phrase_matches(names, ids, form) do
        [] -> nil
        matches -> matches
      end
    end)
  end

  defp singular_forms(target) do
    cond do
      String.ends_with?(target, "es") and String.length(target) > 3 ->
        [String.trim_trailing(target, "es"), String.trim_trailing(target, "s")]

      String.ends_with?(target, "s") and String.length(target) > 2 ->
        [String.trim_trailing(target, "s")]

      true ->
        []
    end
  end

  defp phrase_in?(haystack, needle) do
    haystack == needle or String.contains?(" #{haystack} ", " #{needle} ")
  end

  defp strip_article("the " <> rest), do: rest
  defp strip_article("a " <> rest), do: rest
  defp strip_article("an " <> rest), do: rest
  defp strip_article("my " <> rest), do: rest
  defp strip_article(word), do: word

  defp strip_quantifier("both " <> rest), do: rest
  defp strip_quantifier("all " <> rest), do: rest
  defp strip_quantifier(word), do: word
end
