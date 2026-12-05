defmodule TalesForge.CharacterCreation do
  @moduledoc """
  Player character creation on the unified Character: race, class, the stat
  point buy and a typed name. Pure Elixir (no database, no AI), so the creation
  screen and the persona runner drive the same functions.

  * **Labels** (races, classes) come from `TalesForge.GameCharacter.Defaults.rules/1`,
    the global list extended by the world pack.
  * **Creation rules** come from `priv/characters/creation.json`: the 75-point
    buy with 3–18 per stat (`rules/core_mechanics.md`), the race stat choices
    (Human +1 to any two stats, Elf +1 INT or WIS, from `rules/races.md`), the
    background skill points per class, the derivation inputs for a new player
    character and the starting kit.
  * **Point buy:** the base stats (before race) cost one point per stat point
    and may total at most the budget; spending less is allowed. Each base stat
    and each final stat (after the race modifier) must be within the range. A
    race bonus that would push a stat past the maximum is an error, not a
    silent clamp.
  * **Dice model** (`creation.json` `stat_roll`): the player can choose the
    dice instead of the point buy. `roll_stats/2` rolls 4d6 for each stat and
    drops the lowest die, so each stat is 3 to 18. The player gets one
    re-roll. The rolled stats are fixed and the budget does not apply. A race
    modifier on a rolled stat stops at 3 and 18. Solo and group play use the
    same rules.
  * **Skills** (`creation.json` `skills`):
    a 25-point skill budget where levels 1–3 cost 1 each and levels 4–5 cost 2
    each, a normal cap of 5 and at least 5 skills. One or two **signature
    skills** may go to 7; levels 6–7 cost 3 each. Free levels come first: the
    class package (its three skills at 3, 2 and 1) and the race bonus (Human +5
    and Half-Elf +3 points to the budget; Elf, Dwarf, Gnome and Halfling fixed
    skill levels) and the **past occupation** (`creation.json` `occupation`:
    +2 on its core skills, +1 on its secondary ones; the class suggests one).
    Free levels stack, are subject to the same caps, and any the caps cut off
    come back as points.
  * **Suggestions:** a new draft, or a new class, suggests base stats (the
    suggested base plus the class's stat leanings), race picks (the highest
    eligible base stats), the class's past occupation and a spread skill build (`suggest_skills/1`). Parts
    the player has edited are kept.
  * **`finalize/1`** returns a character in the shape of a pack character file
    (sheet plus levers), ready for `TalesForge.GameSessions.create_session/1`.
    OCEAN, Maslow level, concerns and coins come from `Defaults.derive/3` with
    the draft's race, class and past occupation (like an NPC's) and its seed.

  The functions that change a draft return `{:ok, draft}` or
  `{:error, reason}` for input that can never be valid (an unknown label, a stat
  outside the range, a wrong race pick). The budget and a missing name are
  reported by `validate/1`, so a screen can show them while the player
  rebalances.
  """

  alias TalesForge.CharacterCreation.{Checks, Context, Draft, Sheet, Skills}
  alias TalesForge.CharacterCreation.Options
  alias TalesForge.CharacterCreation.Spread
  alias TalesForge.Game.Mechanics
  alias TalesForge.GameCharacter.{Defaults, PackRules, RulesCheck}

  @stats ~w(STR DEX CON INT WIS CHA)

  @type rules :: %{required(String.t()) => map()}
  @type error :: {atom(), String.t()}

  # --- rules ------------------------------------------------------------------------

  @doc """
  The rules for creating a character in `adventure_id`: `"labels"` (the
  `Defaults` rules) and `"creation"` (`creation.json`, with the pack's
  `class_defaults` for the classes it adds). Raises `ArgumentError`
  if `creation.json` refers to an unknown race or stat. A label without a
  description (one a pack added) is offered with an empty one.
  """
  @spec rules(String.t()) :: rules()
  def rules(adventure_id) when is_binary(adventure_id) do
    labels = Defaults.rules(adventure_id)

    creation =
      creation_path() |> File.read!() |> Jason.decode!() |> PackRules.with_class_defaults(labels)

    RulesCheck.creation!(labels, creation)
    %{"labels" => labels, "creation" => creation}
  end

  @doc """
  What a player chooses from: races and classes (id, description, stat
  modifiers or leanings, race bonus choice, race skill bonus, the class
  package's skills with their free levels and the suggested past occupation),
  the past occupations (description and free skill levels), the point-buy
  limits, the skill rules and the skills with their linked stat. Human and "none" come first.
  """
  @spec options(String.t()) :: Options.t()
  def options(adventure_id) when is_binary(adventure_id),
    do: adventure_id |> rules() |> Options.from_rules()

  # --- building a draft -----------------------------------------------------------

  @doc """
  A new draft for `adventure_id`: Human, no class, suggested stats, race
  picks, past occupation and skills, no name. `opts[:seed_key]` fixes the seed (default: a random UUID).
  """
  @spec new(String.t(), keyword()) :: Draft.t()
  def new(adventure_id, opts \\ []) when is_binary(adventure_id) do
    rules = rules(adventure_id)

    %Draft{adventure_id: adventure_id, seed_key: opts[:seed_key] || Ecto.UUID.generate()}
    |> suggest(rules)
  end

  @doc "Chooses a race. Re-suggests the race picks unless the player set them."
  @spec choose_race(Draft.t(), String.t()) :: {:ok, Draft.t()} | {:error, error()}
  def choose_race(%Draft{} = draft, race) do
    rules = rules(draft.adventure_id)

    if Map.has_key?(rules["labels"]["races"], race) do
      edited = MapSet.delete(draft.edited, :race_picks)
      {:ok, suggest(%{draft | race: race, race_picks: [], edited: edited}, rules)}
    else
      {:error, {:race, "unknown race #{inspect(race)}"}}
    end
  end

  @doc "Chooses a class. Re-suggests the stats, race picks, occupation and skills the player hasn't set."
  @spec choose_class(Draft.t(), String.t()) :: {:ok, Draft.t()} | {:error, error()}
  def choose_class(%Draft{} = draft, class) do
    rules = rules(draft.adventure_id)

    if Map.has_key?(rules["labels"]["classes"], class) do
      {:ok, suggest(%{draft | class: class}, rules)}
    else
      {:error, {:class, "unknown class #{inspect(class)}"}}
    end
  end

  @doc """
  Chooses the past occupation, one of `creation.json` `occupation.choices`.
  The skill build is re-suggested unless the player set it.
  """
  @spec choose_occupation(Draft.t(), String.t()) :: {:ok, Draft.t()} | {:error, error()}
  def choose_occupation(%Draft{} = draft, occupation) do
    rules = rules(draft.adventure_id)

    if occupation in rules["creation"]["occupation"]["choices"] do
      edited = MapSet.put(draft.edited, :occupation)
      {:ok, suggest(%{draft | occupation: occupation, edited: edited}, rules)}
    else
      {:error, {:occupation, "unknown occupation #{inspect(occupation)}"}}
    end
  end

  @doc """
  Sets one base stat (`"STR"` … `"CHA"`, before the race modifier). The value
  must be an integer within the point-buy range; the budget is checked by
  `validate/1`.
  """
  @spec set_stat(Draft.t(), String.t(), integer()) :: {:ok, Draft.t()} | {:error, error()}
  def set_stat(%Draft{} = draft, stat, value) do
    %{"min" => lo, "max" => hi} = rules(draft.adventure_id)["creation"]["point_buy"]

    cond do
      draft.model == "stat_roll" ->
        {:error, {:stats, "rolled stats are fixed; choose point buy to set them"}}

      stat not in @stats ->
        {:error, {:stats, "unknown stat #{inspect(stat)}"}}

      not is_integer(value) or value < lo or value > hi ->
        {:error, {:stats, "#{stat} must be a whole number from #{lo} to #{hi}"}}

      true ->
        {:ok,
         %{
           draft
           | base_stats: Map.put(draft.base_stats, stat, value),
             edited: MapSet.put(draft.edited, :stats)
         }}
    end
  end

  @doc """
  Chooses the stats for a race bonus with a choice: exactly `count` different
  stats from the race's list (Human: two of any; Elf: INT or WIS).
  """
  @spec pick_race_bonus(Draft.t(), [String.t()]) :: {:ok, Draft.t()} | {:error, error()}
  def pick_race_bonus(%Draft{} = draft, picks) when is_list(picks) do
    choice = Options.race_choice(rules(draft.adventure_id)["creation"], draft.race)

    with :ok <- check_picks(choice, picks, draft.race) do
      {:ok, %{draft | race_picks: picks, edited: MapSet.put(draft.edited, :race_picks)}}
    end
  end

  defp check_picks(nil, _picks, race), do: {:error, {:race_picks, "#{race} has no stat choice"}}

  defp check_picks(%{"count" => count, "from" => from}, picks, race) do
    cond do
      length(Enum.uniq(picks)) != count or length(picks) != count ->
        {:error, {:race_picks, "choose #{count} different stats for the #{race} bonus"}}

      not Enum.all?(picks, &(&1 in from)) ->
        {:error, {:race_picks, "the #{race} bonus goes to #{Enum.join(from, " or ")}"}}

      true ->
        :ok
    end
  end

  @doc "Sets the typed name (trimmed). Longer than the maximum is an error; empty is caught by `validate/1`."
  @spec set_name(Draft.t(), String.t()) :: {:ok, Draft.t()} | {:error, error()}
  def set_name(%Draft{} = draft, name) when is_binary(name) do
    name = name |> String.trim() |> String.replace(~r/\s+/u, " ")
    max = rules(draft.adventure_id)["creation"]["name_max_length"]

    if String.length(name) > max,
      do: {:error, {:name, "a name has at most #{max} characters"}},
      else: {:ok, %{draft | name: name}}
  end

  @doc """
  Sets a skill to `level` (its final level). The levels above the free ones
  (class package, race bonus, past occupation) are bought with skill points. A level below the
  free one, above the signature cap, or an unknown skill is an error; the
  budget, the signature count and the minimum number of skills are checked by
  `validate/1`.
  """
  @spec set_skill(Draft.t(), String.t(), integer()) :: {:ok, Draft.t()} | {:error, error()}
  def set_skill(%Draft{} = draft, skill, level) do
    rules = rules(draft.adventure_id)
    %{"signature_cap" => top} = rules["creation"]["skills"]
    free = rules |> Skills.free_levels(draft) |> elem(0) |> Map.get(skill, 0)

    cond do
      not Map.has_key?(Mechanics.skill_stat_map(), skill) ->
        {:error, {:skills, "unknown skill #{inspect(skill)}"}}

      not is_integer(level) or level > top ->
        {:error, {:skills, "#{label(skill)} goes up to #{top} at most"}}

      level < free ->
        {:error, {:skills, "#{label(skill)} starts at #{free} for free; it can't go lower"}}

      true ->
        skills =
          if level == free,
            do: Map.delete(draft.skills, skill),
            else: Map.put(draft.skills, skill, level)

        {:ok, %{draft | skills: skills, edited: MapSet.put(draft.edited, :skills)}}
    end
  end

  @doc """
  Sets the whole skill build at once: exactly these final levels (each as in
  `set_skill/3`); every other skill stays at its free level.
  """
  @spec set_skills(Draft.t(), %{optional(String.t()) => integer()}) ::
          {:ok, Draft.t()} | {:error, error()}
  def set_skills(%Draft{} = draft, levels) when is_map(levels) do
    cleared = %{draft | skills: %{}, edited: MapSet.put(draft.edited, :skills)}

    Enum.reduce_while(levels, {:ok, cleared}, fn {skill, level}, {:ok, acc} ->
      case set_skill(acc, skill, level) do
        {:ok, acc} -> {:cont, {:ok, acc}}
        error -> {:halt, error}
      end
    end)
  end

  @doc "Re-suggests a spread skill build and forgets the skill levels the player set."
  @spec suggest_skills(Draft.t()) :: Draft.t()
  def suggest_skills(%Draft{} = draft) do
    rules = rules(draft.adventure_id)

    %{
      draft
      | skills: Skills.suggested(draft, rules, final_stats(draft, rules)),
        edited: MapSet.delete(draft.edited, :skills)
    }
  end

  # --- dice model -----------------------------------------------------------------

  @typedoc "Returns one die face from 1 to `sides`. `&:rand.uniform/1` is the default."
  @type rng :: (pos_integer() -> pos_integer())

  @doc """
  Rolls the six stats with the `stat_roll` rules (`creation.json`). For each
  stat, the function rolls `dice` dice with `sides` sides and adds the highest
  `keep` dice. With 4d6 and keep 3, each stat is 3 to 18.

  The function is pure: `rng` gives each die face. Inject a fixed `rng` to get
  a known roll. Returns `%{"STR" => value, ...}`.
  """
  @spec roll_stats(map(), rng()) :: %{optional(String.t()) => pos_integer()}
  def roll_stats(%{"dice" => dice, "sides" => sides, "keep" => keep}, rng)
      when is_function(rng, 1) do
    Map.new(@stats, fn stat ->
      faces = for _ <- 1..dice, do: rng.(sides)
      {stat, faces |> Enum.sort(:desc) |> Enum.take(keep) |> Enum.sum()}
    end)
  end

  @doc """
  Chooses the creation model for the stats: `"point_buy"` or `"stat_roll"`.

  The first change to `"stat_roll"` rolls the stats with `rng` and gives the
  re-rolls from the rules. A draft that has a roll keeps it: a change back to
  `"stat_roll"` uses the same roll again. A change to `"point_buy"` gives the
  suggested point-buy stats again. Race picks and skills follow the new stats
  when the player has not set them.
  """
  @spec choose_model(Draft.t(), String.t(), rng()) :: {:ok, Draft.t()} | {:error, error()}
  def choose_model(draft, model, rng \\ &:rand.uniform/1)

  def choose_model(%Draft{model: model} = draft, model, _rng), do: {:ok, draft}

  def choose_model(%Draft{} = draft, model, _rng) when model == "point_buy" do
    rules = rules(draft.adventure_id)

    draft = %{
      draft
      | model: model,
        approved: false,
        edited: MapSet.delete(draft.edited, :stats)
    }

    {:ok, suggest(draft, rules)}
  end

  def choose_model(%Draft{} = draft, "stat_roll", rng) do
    rules = rules(draft.adventure_id)
    roll_rules = rules["creation"]["stat_roll"]

    draft =
      case draft.rolled_stats do
        nil ->
          %{
            draft
            | rolled_stats: roll_stats(roll_rules, rng),
              rerolls_left: roll_rules["rerolls"]
          }

        _rolled ->
          draft
      end

    {:ok, apply_roll(%{draft | model: "stat_roll"}, rules)}
  end

  def choose_model(%Draft{}, model, _rng),
    do: {:error, {:model, "unknown creation model #{inspect(model)}"}}

  @doc """
  Uses one re-roll: rolls all six stats again with `rng`. The new roll
  replaces the old roll. Returns an error in the point-buy model or when the
  player has used all re-rolls.
  """
  @spec reroll_stats(Draft.t(), rng()) :: {:ok, Draft.t()} | {:error, error()}
  def reroll_stats(draft, rng \\ &:rand.uniform/1)

  def reroll_stats(%Draft{model: "stat_roll", rerolls_left: left} = draft, rng) when left > 0 do
    rules = rules(draft.adventure_id)
    rolled = roll_stats(rules["creation"]["stat_roll"], rng)
    {:ok, apply_roll(%{draft | rolled_stats: rolled, rerolls_left: left - 1}, rules)}
  end

  def reroll_stats(%Draft{model: "stat_roll"}, _rng),
    do: {:error, {:stats, "you used your re-roll; the stats stay as rolled"}}

  def reroll_stats(%Draft{}, _rng),
    do: {:error, {:stats, "choose the dice to roll the stats"}}

  # The rolled stats become the base stats. Picks and skills follow them.
  defp apply_roll(draft, rules) do
    %{draft | base_stats: draft.rolled_stats, edited: MapSet.put(draft.edited, :stats)}
    |> then(fn d ->
      if MapSet.member?(d.edited, :race_picks),
        do: d,
        else: %{d | race_picks: suggested_picks(d, rules)}
    end)
    |> then(fn d ->
      if MapSet.member?(d.edited, :skills),
        do: d,
        else: %{d | skills: Skills.suggested(d, rules, final_stats(d, rules))}
    end)
  end

  # --- reading a draft ------------------------------------------------------------

  @doc "Points spent on the base stats."
  @spec points_spent(Draft.t()) :: integer()
  def points_spent(%Draft{base_stats: stats}), do: stats |> Map.values() |> Enum.sum()

  @doc "Points left in the budget (negative when overspent)."
  @spec points_left(Draft.t()) :: integer()
  def points_left(%Draft{} = draft),
    do: rules(draft.adventure_id)["creation"]["point_buy"]["budget"] - points_spent(draft)

  @doc "The race's stat modifiers for this draft, with the race picks applied."
  @spec race_modifiers(Draft.t()) :: %{optional(String.t()) => integer()}
  def race_modifiers(%Draft{} = draft), do: race_modifiers(draft, rules(draft.adventure_id))

  @doc "The final stats: base stats plus the race modifiers (not clamped)."
  @spec final_stats(Draft.t()) :: %{optional(String.t()) => integer()}
  def final_stats(%Draft{} = draft), do: final_stats(draft, rules(draft.adventure_id))

  @doc """
  The free skill levels: the class package, the race's fixed skill bonus and
  the past occupation, after the caps.
  """
  @spec free_skills(Draft.t()) :: %{optional(String.t()) => pos_integer()}
  def free_skills(%Draft{} = draft),
    do: draft.adventure_id |> rules() |> Skills.free_levels(draft) |> elem(0)

  @doc "The final skill levels: for each skill the higher of its free level and the level set."
  @spec skill_levels(Draft.t()) :: %{optional(String.t()) => pos_integer()}
  def skill_levels(%Draft{} = draft), do: Skills.levels(draft, rules(draft.adventure_id))

  @doc """
  The skill budget: the base budget, plus the race's pool bonus, plus the
  points refunded for free levels the caps cut off.
  """
  @spec skill_budget(Draft.t()) :: non_neg_integer()
  def skill_budget(%Draft{} = draft), do: Skills.budget(draft, rules(draft.adventure_id))

  @doc "Skill points spent on the bought levels."
  @spec skill_points_spent(Draft.t()) :: non_neg_integer()
  def skill_points_spent(%Draft{} = draft),
    do: Skills.points_spent(draft, rules(draft.adventure_id))

  @doc "Skill points left (negative when overspent)."
  @spec skill_points_left(Draft.t()) :: integer()
  def skill_points_left(%Draft{} = draft) do
    rules = rules(draft.adventure_id)
    Skills.budget(draft, rules) - Skills.points_spent(draft, rules)
  end

  @doc "The skills above the normal cap (at most two)."
  @spec signature_skills(Draft.t()) :: [String.t()]
  def signature_skills(%Draft{} = draft) do
    rules = rules(draft.adventure_id)
    cap = rules["creation"]["skills"]["cap"]
    for {skill, level} <- Enum.sort(Skills.levels(draft, rules)), level > cap, do: skill
  end

  @doc """
  The price of raising a skill from level `from` to level `to` (0 when `to`
  is not above `from`), from `creation.json` `level_costs`.

      iex> TalesForge.CharacterCreation.level_cost("tin_valley", 0, 25)
      35
      iex> TalesForge.CharacterCreation.level_cost("tin_valley", 15, 35)
      50
  """
  @spec level_cost(String.t(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  def level_cost(adventure_id, from, to),
    do: Spread.cost(rules(adventure_id)["creation"]["skills"], from, to)

  @doc """
  Checks a draft against the rules. Returns `:ok` or `{:error, errors}`, each
  error a `{field, message}` pair (`:name`, `:stats`, `:race_picks`,
  `:skills`, `:approval`).
  """
  @spec validate(Draft.t()) :: :ok | {:error, [error()]}
  def validate(%Draft{} = draft) do
    case draft |> context() |> Checks.errors() do
      [] -> :ok
      errors -> {:error, errors}
    end
  end

  defp context(draft) do
    rules = rules(draft.adventure_id)

    %Context{
      draft: draft,
      rules: rules,
      points_spent: points_spent(draft),
      modifiers: race_modifiers(draft, rules),
      final_stats: final_stats(draft, rules),
      skill_errors: Skills.errors(draft, rules),
      skill_levels: Skills.levels(draft, rules),
      skill_points_spent: Skills.points_spent(draft, rules)
    }
  end

  @doc """
  The finished character, in the shape of a pack character file: the sheet
  (`id`, `name`, `race`, `class`, `stats`, `skills`, wounds, coins, inventory)
  plus the levers (`ocean`, `maslow`, `concerns`) and `creation` (how it was
  made). The id is `pc_` plus the name as a slug, so it can't clash with an
  NPC. Returns `{:error, errors}` if `validate/1` fails.
  """
  @spec finalize(Draft.t()) :: {:ok, map()} | {:error, [error()]}
  def finalize(%Draft{} = draft) do
    ctx = context(draft)

    case Checks.errors(ctx) do
      [] -> {:ok, Sheet.build(ctx, slug(draft.name))}
      errors -> {:error, errors}
    end
  end

  @doc """
  The player character id for a typed name: `pc_` plus the name as a
  lowercase ASCII slug (`pc_` alone when nothing is left).
  """
  @spec slug(String.t()) :: String.t()
  def slug(name) when is_binary(name) do
    base =
      name
      |> String.normalize(:nfd)
      |> String.replace(~r/\p{Mn}/u, "")
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9]+/, "_")
      |> String.trim("_")
      |> String.slice(0, 40)

    "pc_" <> base
  end

  # --- internals ------------------------------------------------------------------

  defp suggest(%Draft{} = draft, rules) do
    draft
    |> then(fn d ->
      if MapSet.member?(d.edited, :stats),
        do: d,
        else: %{d | base_stats: suggested_stats(d, rules)}
    end)
    |> then(fn d ->
      if MapSet.member?(d.edited, :race_picks),
        do: d,
        else: %{d | race_picks: suggested_picks(d, rules)}
    end)
    |> then(fn d ->
      if MapSet.member?(d.edited, :occupation),
        do: d,
        else: %{d | occupation: rules["creation"]["occupation"]["class_defaults"][d.class]}
    end)
    |> then(fn d ->
      if MapSet.member?(d.edited, :skills),
        do: d,
        else: %{d | skills: Skills.suggested(d, rules, final_stats(d, rules))}
    end)
  end

  defp suggested_stats(draft, rules) do
    %{"min" => lo, "max" => hi} = rules["creation"]["point_buy"]
    base = rules["creation"]["suggested_base"]
    leanings = rules["labels"]["classes"][draft.class]["stats"]

    Map.new(@stats, fn stat ->
      {stat, (base + Map.get(leanings, stat, 0)) |> max(lo) |> min(hi)}
    end)
  end

  defp suggested_picks(draft, rules) do
    case Options.race_choice(rules["creation"], draft.race) do
      nil ->
        []

      %{"count" => count, "from" => from} ->
        from
        |> Enum.sort_by(
          &{-Map.get(draft.base_stats, &1, 0), Enum.find_index(@stats, fn s -> s == &1 end)}
        )
        |> Enum.take(count)
        |> Enum.sort_by(fn s -> Enum.find_index(@stats, &(&1 == s)) end)
    end
  end

  defp race_modifiers(draft, rules) do
    fixed = rules["labels"]["races"][draft.race]["stats"]

    case Options.race_choice(rules["creation"], draft.race) do
      nil ->
        fixed

      %{"amount" => amount, "replaces" => replaces} ->
        without = Map.merge(fixed, replaces, fn _stat, value, replaced -> value - replaced end)

        draft.race_picks
        |> Enum.reduce(without, fn stat, acc -> Map.update(acc, stat, amount, &(&1 + amount)) end)
        |> Map.reject(fn {_stat, value} -> value == 0 end)
    end
  end

  defp final_stats(%Draft{model: "stat_roll"} = draft, rules) do
    %{"min" => lo, "max" => hi} = rules["creation"]["stat_roll"]
    modifiers = race_modifiers(draft, rules)

    Map.new(@stats, fn stat ->
      {stat,
       (Map.get(draft.base_stats, stat, 0) + Map.get(modifiers, stat, 0)) |> max(lo) |> min(hi)}
    end)
  end

  defp final_stats(draft, rules) do
    modifiers = race_modifiers(draft, rules)
    Map.new(@stats, &{&1, Map.get(draft.base_stats, &1, 0) + Map.get(modifiers, &1, 0)})
  end

  defp label(skill), do: skill |> String.replace("_", " ") |> String.capitalize()

  # Resolved at runtime: in a release priv is not at its build path.
  defp creation_path,
    do: Path.join([:code.priv_dir(:ex_tales_forge), "characters", "creation.json"])
end
