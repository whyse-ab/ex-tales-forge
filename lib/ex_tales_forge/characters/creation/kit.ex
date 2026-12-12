defmodule TalesForge.Characters.Creation.Kit do
  @moduledoc """
  The starting inventory of a new character (`docs/decisions.md`, 2026-12-05).

  * **Catalogue:** `priv/characters/items.json` is the one `id`, `name` and
    `copper_value` of each item.
  * **Kit:** `creation.json` `starting_kit` has the shared `basics` and one
    list per class (`classes`). A pack may replace `basics` or the list of a
    class in its `character_defaults.json`
    (`with_pack!/2`).
  * **Carry:** at Begin (`TalesForge.Characters.Creation.Begin.Character`), a
    catalogue item that the player's own Carry text names (as a whole word, by
    its readable id or its name) is added once, if the kit does not have it.
    Text the GM or the fill on Begin wrote adds nothing.

  `with_pack!/2` makes sure that each class has a kit and that each kit id is
  in the catalogue.
  """

  @doc "The catalogue items, in price order."
  @spec catalogue() :: [map()]
  def catalogue do
    Path.join(:code.priv_dir(:ex_tales_forge), "characters/items.json")
    |> File.read!()
    |> Jason.decode!()
    |> Map.fetch!("items")
  end

  @doc """
  The starting inventory of a new `class`: the basics, then the class kit.
  Each item has the catalogue `name` and `copper_value`.
  """
  @spec inventory(map(), String.t()) :: [map()]
  def inventory(%{"starting_kit" => kit}, class) do
    by_id = Map.new(catalogue(), &{&1["id"], &1})
    Enum.map(merge(kit["basics"] ++ kit["classes"][class]), &item(&1, by_id[&1["id"]]))
  end

  @doc """
  `sheet` with one of each catalogue item that the player's own Carry part in
  `parts` names added to its inventory, if the inventory does not have it.
  """
  @spec with_carry(map(), map()) :: map()
  def with_carry(%{"inventory" => inventory} = sheet, parts) do
    by_id = Map.new(catalogue(), &{&1["id"], &1})
    have = MapSet.new(inventory, & &1["id"])

    new =
      for id <- named(carry(parts), by_id),
          not MapSet.member?(have, id),
          do: item(%{"id" => id, "quantity" => 1}, by_id[id])

    %{sheet | "inventory" => inventory ++ new}
  end

  @doc """
  `creation` with the pack's `starting_kit` from `labels` (the pack's
  `basics` replace the shared list, and its `classes` replace the kit of each
  class it names), checked: it raises `ArgumentError` when a class in `labels`
  has no kit, or a kit names an id that is not in the catalogue.
  """
  @spec with_pack!(map(), map()) :: map()
  def with_pack!(creation, labels) do
    pack = labels["starting_kit"] || %{}
    base = creation["starting_kit"]

    kit = %{
      "basics" => pack["basics"] || base["basics"],
      "classes" => Map.merge(base["classes"], pack["classes"] || %{})
    }

    check!(Map.keys(labels["classes"]) -- Map.keys(kit["classes"]), "no kit for class")
    check!(unknown_ids(kit), "unknown item")
    Map.put(creation, "starting_kit", kit)
  end

  defp check!([], _message), do: :ok
  defp check!(ids, message), do: raise(ArgumentError, "starting_kit: #{message} #{inspect(ids)}")

  defp unknown_ids(kit) do
    known = MapSet.new(catalogue(), & &1["id"])
    rows = kit["basics"] ++ Enum.concat(Map.values(kit["classes"]))
    for %{"id" => id} <- rows, not MapSet.member?(known, id), uniq: true, do: id
  end

  defp item(%{"id" => id, "quantity" => qty}, catalogued),
    do: %{
      "id" => id,
      "name" => catalogued["name"],
      "quantity" => qty,
      "copper_value" => catalogued["copper_value"]
    }

  # The same id twice in the basics and a class kit is one row.
  defp merge(rows) do
    rows
    |> Enum.group_by(& &1["id"], & &1["quantity"])
    |> then(fn qty ->
      rows
      |> Enum.uniq_by(& &1["id"])
      |> Enum.map(&%{"id" => &1["id"], "quantity" => Enum.sum(qty[&1["id"]])})
    end)
  end

  # The Carry text when the player wrote it, else "".
  defp carry(parts) do
    case parts["carry"] do
      %{set_by: by, value: text} when by in [:player, :tweak] and is_binary(text) -> text
      _other -> ""
    end
  end

  # The catalogue ids that `text` names as whole words, in catalogue order.
  defp named("", _by_id), do: []

  defp named(text, by_id) do
    for {id, item} <- Enum.sort_by(by_id, fn {_id, i} -> {i["copper_value"], i["id"]} end),
        Enum.any?(terms(id, item), &word?(text, &1)),
        do: id
  end

  defp terms(id, item),
    do: Enum.uniq([String.replace(id, "_", " "), String.downcase(item["name"])])

  defp word?(text, term),
    do: Regex.match?(~r/(?<![\p{L}'])#{Regex.escape(term)}s?(?![\p{L}])/iu, text)
end
