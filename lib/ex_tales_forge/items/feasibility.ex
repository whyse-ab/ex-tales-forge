defmodule TalesForge.Items.Feasibility do
  @moduledoc """
  Inventory feasibility: the stock of each seed NPC fits its occupation
  (issue 834, decision 0030). A tavern keeper has food and drink, a smith
  has tools or smith goods.

  The rules are data in `priv/rules/inventory_feasibility.json`. Each
  occupation has a list of requirements. A requirement is
  `%{"any_of" => [item ids]}` or `%{"group" => name}`. The stock must hold at
  least one of the items of each requirement. The group `"catalogue"` is
  every item of `priv/characters/items.json`. An occupation with no rule is
  not checked.

  `check/3` and `unknown_item_ids/2` are pure. `seed_failures/0` reads the
  files and runs the check over every seed NPC file.

      iex> rules = %{"groups" => %{"drink" => ["ale_mug"]}, "occupations" => %{"barkeep" => [%{"group" => "drink"}]}}
      iex> npc = %{"id" => "kat", "derive" => %{"occupation" => "barkeep"}, "stock" => []}
      iex> TalesForge.Items.Feasibility.check([{"kat.json", npc}], rules, ["ale_mug"])
      [%{character: "kat", file: "kat.json", occupation: "barkeep", missing: "group drink", items: ["ale_mug"]}]
  """

  @catalogue_group "catalogue"

  @type failure :: %{
          character: String.t(),
          file: String.t(),
          occupation: String.t(),
          missing: String.t(),
          items: [String.t()]
        }

  @doc "The failures of every seed NPC file against the rules file."
  @spec seed_failures() :: [failure()]
  def seed_failures do
    root = :code.priv_dir(:ex_tales_forge) |> to_string() |> Path.dirname()
    npcs = Enum.map(seed_files(), &{Path.relative_to(&1, root), read_json!(&1)})
    check(npcs, rules(), catalogue_ids())
  end

  @doc """
  The failures of `npcs` (a list of `{file, definition}`) against `rules`.
  `catalogue` is the list of item ids of the catalogue.
  """
  @spec check([{String.t(), map()}], map(), [String.t()]) :: [failure()]
  def check(npcs, rules, catalogue) do
    for {file, npc} <- npcs,
        occupation = get_in(npc, ["derive", "occupation"]),
        requirement <- Map.get(rules["occupations"], occupation, []),
        {missing, items} = expand(requirement, rules, catalogue),
        not Enum.any?(stock_ids(npc), &(&1 in items)) do
      %{
        character: npc["id"] || npc["name"],
        file: file,
        occupation: occupation,
        missing: missing,
        items: items
      }
    end
  end

  @doc "The item ids in `rules` that the `catalogue` ids do not hold."
  @spec unknown_item_ids(map(), [String.t()]) :: [String.t()]
  def unknown_item_ids(rules, catalogue) do
    group_ids = rules["groups"] |> Map.values() |> List.flatten()

    rule_ids =
      for {_occupation, requirements} <- rules["occupations"],
          %{"any_of" => ids} <- requirements,
          id <- ids,
          do: id

    Enum.uniq(group_ids ++ rule_ids) -- catalogue
  end

  @doc "The group names that the rules use but do not define."
  @spec unknown_groups(map()) :: [String.t()]
  def unknown_groups(rules) do
    for {_occupation, requirements} <- rules["occupations"],
        %{"group" => name} <- requirements,
        name != @catalogue_group,
        not Map.has_key?(rules["groups"], name),
        uniq: true,
        do: name
  end

  @doc "A failure as one line of text: file, character and the missing goods."
  @spec describe(failure()) :: String.t()
  def describe(%{missing: "group " <> @catalogue_group} = f) do
    "#{f.file}: #{f.character} (#{f.occupation}) needs at least one item of group catalogue: " <>
      "any item of priv/characters/items.json"
  end

  def describe(f) do
    "#{f.file}: #{f.character} (#{f.occupation}) needs at least one item of " <>
      "#{f.missing}: #{Enum.join(f.items, ", ")}"
  end

  @doc "The rules file, decoded."
  @spec rules() :: map()
  def rules, do: read_json!(priv("rules/inventory_feasibility.json"))

  @doc "The item ids of the shared catalogue `priv/characters/items.json`."
  @spec catalogue_ids() :: [String.t()]
  def catalogue_ids do
    priv("characters/items.json") |> read_json!() |> Map.fetch!("items") |> Enum.map(& &1["id"])
  end

  @doc "The seed NPC files: `priv/npcs/` and the `npcs/` folders of every adventure pack."
  @spec seed_files() :: [String.t()]
  def seed_files do
    Enum.sort(
      Path.wildcard(priv("npcs/*.json")) ++ Path.wildcard(priv("adventures/**/npcs/*.json"))
    )
  end

  defp expand(%{"any_of" => ids}, _rules, _catalogue), do: {"any of", ids}

  defp expand(%{"group" => @catalogue_group}, _rules, catalogue),
    do: {"group catalogue", catalogue}

  defp expand(%{"group" => name}, rules, _catalogue),
    do: {"group #{name}", Map.fetch!(rules["groups"], name)}

  defp stock_ids(npc) do
    for item <- List.wrap(npc["stock"]) ++ List.wrap(npc["inventory"]),
        is_map(item),
        do: item["id"]
  end

  defp priv(path), do: Path.join(:code.priv_dir(:ex_tales_forge), path)

  defp read_json!(path), do: path |> File.read!() |> Jason.decode!()
end
