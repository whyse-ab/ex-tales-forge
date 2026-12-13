defmodule TalesForge.Characters.Defaults.Inputs do
  @moduledoc """
  The input labels a character's defaults are derived from. A label left out
  (or nil) takes its default.
  """

  defstruct race: "human",
            class: "none",
            standing: "commoner",
            occupation: "laborer",
            seniority: "journeyman"

  @type t :: %__MODULE__{
          race: String.t(),
          class: String.t(),
          standing: String.t(),
          occupation: String.t(),
          seniority: String.t()
        }

  # Each input with the rules table that must know it, in check order.
  @tables [
    race: "races",
    class: "classes",
    standing: "standings",
    occupation: "occupations",
    seniority: "seniority"
  ]

  @doc "The default labels, as the string-keyed map `Defaults.input_defaults/0` returns."
  @spec defaults() :: %{String.t() => String.t()}
  def defaults, do: Map.new(@tables, fn {key, _} -> {Atom.to_string(key), default(key)} end)

  defp default(key), do: Map.fetch!(%__MODULE__{}, key)

  @doc """
  The labels in `inputs` (string keys), defaults for the rest. Raises
  `ArgumentError` for a label the rules table does not know.
  """
  @spec resolve!(map(), map()) :: t()
  def resolve!(inputs, rules) when is_map(inputs) do
    resolved =
      Enum.reduce(@tables, %__MODULE__{}, fn {key, _table}, acc ->
        case inputs[Atom.to_string(key)] do
          nil -> acc
          value -> Map.put(acc, key, value)
        end
      end)

    Enum.each(@tables, fn {key, table} -> known!(rules[table], key, Map.fetch!(resolved, key)) end)

    resolved
  end

  defp known!(table, key, value) do
    unless Map.has_key?(table, value),
      do: raise(ArgumentError, "unknown #{key} #{inspect(value)}")
  end
end

defmodule TalesForge.Characters.Defaults.Picked do
  @moduledoc "The rules rows that resolved inputs pick: race, class, standing, occupation and seniority tier."
  alias TalesForge.Characters.Defaults.Inputs

  defstruct race: %{}, class: %{}, standing: %{}, occupation: %{}, tier: 0

  @type t :: %__MODULE__{
          race: map(),
          class: map(),
          standing: map(),
          occupation: map(),
          tier: non_neg_integer()
        }

  @doc "The rows of `rules` for `inputs`."
  @spec from(Inputs.t(), map()) :: t()
  def from(%Inputs{} = inputs, rules) do
    %__MODULE__{
      race: rules["races"][inputs.race],
      class: rules["classes"][inputs.class],
      standing: rules["standings"][inputs.standing],
      occupation: rules["occupations"][inputs.occupation],
      tier: rules["seniority"][inputs.seniority]
    }
  end
end

defmodule TalesForge.Characters.Defaults do
  @moduledoc """
  Character defaults derived in pure Elixir from race, class, social standing,
  occupation and seniority (Character plan, section 7). People are assumed to
  be reasonably skilled at their job and to have a typical personality for it.

  * **Rules** come from the global base `priv/characters/defaults.json`,
    extended per world by `priv/adventures/<id>/character_defaults.json`. A pack
    may add labels, never redefine or remove a base one (`rules/1`).
  * **`derive/3`** turns inputs into stats, skills, OCEAN, a Maslow level,
    concerns and coins. Skills are deterministic (so trainer gaps are
    predictable); stats and OCEAN get a small variation of −1, 0 or +1 from a
    per-character seed (`seed/2`), so two innkeepers differ but a character is
    stable on reload.
  * **`merge/2`** lays authored overrides over the defaults: maps per key
    (stats, skills, OCEAN), scalars and lists replace, a skill set to 0 is
    removed.
  * **`apply/3`** does both for an authored definition with a `derive` block.

  No database, no AI.
  """

  alias TalesForge.Characters.Defaults.{Inputs, Picked}
  alias TalesForge.Characters.{Levers, PackRules, RulesCheck}

  @stats ~w(STR DEX CON INT WIS CHA)
  @max_concerns 3

  @type rules :: %{required(String.t()) => map() | list()}
  @type inputs :: %{optional(String.t()) => String.t()}

  @doc "Input labels used when a `derive` block leaves one out."
  @spec input_defaults() :: inputs()
  def input_defaults, do: Inputs.defaults()

  @doc """
  The rules for an adventure: the global base extended by the pack's
  `character_defaults.json`, if any. A pack may add `class_defaults`: the
  default past occupation of a class it adds or of a base class (the pack's
  wins). Raises `ArgumentError` if a pack redefines a base label or a table
  refers to an unknown skill, stat, trait, Maslow level or concern focus.
  """
  @spec rules(String.t() | nil) :: rules()
  def rules(adventure_id \\ nil) do
    base = read!(base_path())

    case adventure_id && pack_path(adventure_id) do
      path when is_binary(path) ->
        if File.exists?(path),
          do: extend_rules!(base, read!(path), path),
          else: RulesCheck.labels!(base)

      _ ->
        RulesCheck.labels!(base)
    end
  end

  @doc false
  # Base rules extended by one pack's additions, then validated. Public for tests.
  @spec extend_rules!(rules(), map(), String.t()) :: rules()
  def extend_rules!(base, pack, source),
    do: base |> PackRules.extend!(pack, source) |> RulesCheck.labels!()

  @doc "A stable integer seed for one character: a hash of the session id and the character key."
  @spec seed(String.t() | nil, String.t()) :: non_neg_integer()
  def seed(session_id, character_key), do: :erlang.phash2({to_string(session_id), character_key})

  @doc """
  Derives defaults from `inputs` (`race`, `class`, `standing`, `occupation`,
  `seniority`; missing ones take `input_defaults/0`). Returns a map with string
  keys: `stats`, `skills`, `ocean`, `maslow`, `concerns`, `coins`. Raises
  `ArgumentError` for an unknown label.
  """
  @spec derive(inputs(), rules(), integer()) :: map()
  def derive(inputs, rules, seed) when is_map(inputs) and is_integer(seed) do
    inputs |> Inputs.resolve!(rules) |> Picked.from(rules) |> sheet(seed)
  end

  defp sheet(%Picked{} = p, seed) do
    %{
      "stats" => stats(p.race, p.class, seed),
      "skills" => skills(p.occupation, p.class, p.tier),
      "ocean" => ocean(p.race, p.occupation, seed),
      "maslow" => maslow(p.occupation["maslow"], p.standing["maslow_floor"]),
      "concerns" => concerns(p.occupation, p.standing),
      # QA 2026-10-14 21:15: a standing lists "20s 300c"; the sheet keeps it
      # converted up ("1g").
      "coins" => TalesForge.Turn.Trade.Inventory.normalize_coins(p.standing["coins"])
    }
  end

  @doc """
  Lays authored `overrides` over derived `defaults`. `stats`, `skills` and
  `ocean` merge per key; every other key replaces. A skill set to 0 is removed.
  """
  @spec merge(map(), map()) :: map()
  def merge(defaults, overrides) when is_map(defaults) and is_map(overrides) do
    defaults |> Map.merge(overrides, &merge_field/3) |> drop_zero_skills()
  end

  # stats, skills and ocean merge key by key; any other field is replaced.
  defp merge_field(key, d, o) when key in ~w(stats skills ocean) and is_map(d) and is_map(o),
    do: Map.merge(d, o)

  defp merge_field(_key, _d, o), do: o

  defp drop_zero_skills(%{"skills" => skills} = merged) when is_map(skills),
    do: Map.put(merged, "skills", Map.reject(skills, fn {_k, v} -> v == 0 end))

  defp drop_zero_skills(merged), do: merged

  @doc """
  Applies the defaults to an authored definition that has a `derive` block.

  The authored keys are the overrides. OCEAN authored as
  `motivations.personality_traits` counts as an `ocean` override (the GM prompt
  keeps reading the authored traits). The result keeps the `derive` block and
  adds the derived `stats`, `skills`, `ocean`, `maslow`, `concerns` and `coins`
  where the author didn't set them. A definition without `derive` is returned
  unchanged.
  """
  @spec apply(map(), rules(), integer()) :: map()
  def apply(%{"derive" => inputs} = definition, rules, seed) when is_map(inputs) do
    inputs = maybe_put_race(inputs, definition["race"])

    overrides =
      case get_in(definition, ["motivations", "personality_traits"]) do
        traits when is_map(traits) -> Map.put_new(definition, "ocean", traits)
        _ -> definition
      end

    inputs |> derive(rules, seed) |> merge(overrides)
  end

  def apply(definition, _rules, _seed) when is_map(definition), do: definition

  defp maybe_put_race(inputs, race) when is_binary(race), do: Map.put_new(inputs, "race", race)
  defp maybe_put_race(inputs, _race), do: inputs

  @doc "Checks a `derive` block against the rules; raises `ArgumentError` naming `source`."
  @spec validate_inputs!(map(), rules(), String.t()) :: :ok
  def validate_inputs!(inputs, rules, source) when is_map(inputs) do
    Inputs.resolve!(inputs, rules)
    :ok
  rescue
    e in ArgumentError ->
      reraise ArgumentError, "#{source}: #{Exception.message(e)}", __STACKTRACE__
  end

  # --- derivation ---------------------------------------------------------------

  defp stats(race, class, seed) do
    Map.new(@stats, fn stat ->
      value =
        10 + Map.get(race["stats"], stat, 0) + Map.get(class["stats"], stat, 0) +
          variation(seed, stat)

      {stat, clamp(value, 3, 18)}
    end)
  end

  defp skills(occupation, class, tier) do
    secondary = Map.new(occupation["secondary"], &{&1, div(tier, 2)})
    core = Map.new(occupation["core"], &{&1, tier})

    class["skills"]
    |> Map.new(&{&1, 15})
    |> Map.merge(secondary, fn _k, a, b -> max(a, b) end)
    |> Map.merge(core, fn _k, a, b -> max(a, b) end)
  end

  defp ocean(race, occupation, seed) do
    Map.new(Levers.ocean_traits(), fn trait ->
      value =
        5 + Map.get(race["ocean"], trait, 0) + Map.get(occupation["ocean"], trait, 0) +
          variation(seed, trait)

      {trait, clamp(value, 1, 10)}
    end)
  end

  # The lower need wins: a noble who is hungry is still hungry.
  defp maslow(level, nil), do: level

  defp maslow(level, floor) do
    levels = Levers.maslow_levels()
    if index(levels, floor) < index(levels, level), do: floor, else: level
  end

  defp concerns(occupation, standing) do
    (occupation["concerns"] ++ List.wrap(standing["concern"]))
    |> Enum.sort_by(&(-Map.get(&1, "priority", 5)))
    |> Enum.take(@max_concerns)
  end

  defp variation(seed, key), do: :erlang.phash2({seed, key}, 3) - 1

  defp clamp(value, lo, hi), do: value |> max(lo) |> min(hi)

  defp index(list, item), do: Enum.find_index(list, &(&1 == item))

  # --- rules ----------------------------------------------------------------------

  defp read!(path), do: path |> File.read!() |> Jason.decode!()

  # Resolved at runtime: in a release priv is not at its build path.
  defp base_path, do: Path.join([:code.priv_dir(:ex_tales_forge), "characters", "defaults.json"])

  defp pack_path(adventure_id),
    do:
      Path.join([
        :code.priv_dir(:ex_tales_forge),
        "adventures",
        adventure_id,
        "character_defaults.json"
      ])
end

defmodule TalesForge.Characters.PackRules do
  @moduledoc """
  How a pack's `character_defaults.json` extends the base character rules:
  new labels only, more concern focuses, `class_defaults`, the default
  past occupation of a class (one it adds, or a base class it overrides), and
  `starting_kit` (`TalesForge.Characters.Creation.Kit.with_pack!/2`).
  """

  @tables ~w(seniority races classes standings occupations)

  @doc """
  `base` extended by one pack's `character_defaults.json` (`source` names it
  in errors). Raises `ArgumentError` on an unknown key or a redefined base
  label. A pack's `class_defaults` may also override a base class's default.
  """
  @spec extend!(map(), map(), String.t()) :: map()
  def extend!(base, pack, source), do: Enum.reduce(pack, base, &extend_key!(&2, &1, source))

  defp extend_key!(acc, {"_doc", _extra}, _source), do: acc

  defp extend_key!(acc, {"concern_focuses", extra}, _source),
    do: Map.update!(acc, "concern_focuses", &Enum.uniq(&1 ++ extra))

  defp extend_key!(acc, {key, extra}, _source)
       when key in ["class_defaults", "starting_kit"] and is_map(extra),
       do: Map.put(acc, key, extra)

  defp extend_key!(acc, {table, extra}, source) when table in @tables and is_map(extra) do
    no_clash!(acc[table], {table, extra}, source)
    Map.update!(acc, table, &Map.merge(&1, extra))
  end

  defp extend_key!(_acc, {key, _extra}, source),
    do: raise(ArgumentError, "#{source}: unknown key #{inspect(key)}")

  defp no_clash!(base, {table, extra}, source) do
    case extra |> Map.keys() |> Enum.filter(&Map.has_key?(base, &1)) do
      [] -> :ok
      clash -> raise ArgumentError, "#{source}: cannot redefine base #{table} #{inspect(clash)}"
    end
  end

  @doc """
  `creation` (creation.json) with the pack's `class_defaults` from `labels`
  added to `occupation.class_defaults`; the pack's default wins.
  """
  @spec with_class_defaults(map(), map()) :: map()
  def with_class_defaults(creation, %{"class_defaults" => defaults}),
    do: update_in(creation, ["occupation", "class_defaults"], &Map.merge(&1, defaults))

  def with_class_defaults(creation, _labels), do: creation
end
