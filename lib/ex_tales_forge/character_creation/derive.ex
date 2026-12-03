defmodule TalesForge.CharacterCreation.Derive do
  @moduledoc """
  The character an agreed creation conversation stands for, as a pure
  function of canon ids: the numbers come from Elixir, never from the GM
  (docs/call-types.md, `creation_gm` exception).

      Derive.character("tin_valley", %{
        people: "dwarf", class: "warrior", origin: "miner",
        name: "Senn", seed_key: "..."
      })
      #=> {:ok, %{"id" => "pc_senn", "stats" => ..., "skills" => ..., "ocean" => ..., ...}}

  `people` is a race id, `class` a class id and `origin` a past occupation id
  of the adventure's rules (the same ids as `TalesForge.Game.WorldCanon`).

  * **Stats.** The class's leanings on the suggested base, then the GM's
    `TalesForge.CharacterCreation.Leanings` (`strong` / `weak`), kept within
    the point-buy range and budget (`creation.json` `point_buy`; see
    `TalesForge.CharacterCreation.Derive.Leaned`), then the race modifiers. A
    race with a choice (Human: two stats) puts it on the two highest base stats.
  * **Skills.** The class package, the race bonus and the origin as free
    levels, then the suggested spread of the skill budget
    (`TalesForge.CharacterCreation.Skills`).
  * **OCEAN, Maslow, concerns, coins.** `TalesForge.GameCharacter.Defaults.derive/3`
    from the race, class and origin, with the seed `seed_key`, then the GM's
    `higher` / `lower` leanings on OCEAN. The same picks, leanings and key give
    the same character.

  The result is the shape of a pack character file, ready for
  `TalesForge.GameSessions.create_session/1`. Before it returns, it passes the
  checks of `TalesForge.CharacterCreation.Checks` (point-buy budget, stat
  range, race picks, skill budget, signature skills, at least 5 skills and a
  name), so a character that is not legal comes back as `{:error, errors}`.

  It does not use the step-by-step draft functions of
  `TalesForge.CharacterCreation` (`new/2`, `choose_*`, `set_*`, `finalize/1`).
  It reads the rules through `TalesForge.CharacterCreation.rules/1` and the
  name through `TalesForge.CharacterCreation.slug/1`.
  """

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.{Checks, Context, Draft, Leanings, Options, Sheet, Skills}
  alias TalesForge.CharacterCreation.Derive.Leaned

  @stats ~w(STR DEX CON INT WIS CHA)

  @type picks :: %{
          required(:people) => String.t(),
          required(:class) => String.t(),
          required(:origin) => String.t(),
          required(:name) => String.t(),
          required(:seed_key) => String.t(),
          optional(:leanings) => Leanings.t()
        }

  @type error :: {atom(), String.t()} | {:unknown_id, String.t(), term()}

  @doc "The legal character for `picks` in `adventure_id`, or why there is none."
  @spec character(String.t(), picks()) :: {:ok, map()} | {:error, [error()]}
  def character(adventure_id, %{} = picks) when is_binary(adventure_id) do
    rules = CC.rules(adventure_id)

    with :ok <- known(rules, picks) do
      draft = draft(adventure_id, picks, rules)
      ctx = context(draft, rules)

      case Checks.errors(ctx) do
        [] -> {:ok, ctx |> Sheet.build(CC.slug(draft.name)) |> leaned_ocean(leanings(picks))}
        errors -> {:error, errors}
      end
    end
  end

  defp leanings(picks), do: Map.get(picks, :leanings) || %{}

  defp leaned_ocean(sheet, leanings), do: Map.update!(sheet, "ocean", &Leaned.ocean(&1, leanings))

  defp known(rules, picks) do
    checks = [
      {"people", picks.people, Map.keys(rules["labels"]["races"])},
      {"class", picks.class, Map.keys(rules["labels"]["classes"])},
      {"origin", picks.origin, rules["creation"]["occupation"]["choices"]}
    ]

    case Enum.find(checks, fn {_kind, id, ids} -> id not in ids end) do
      nil -> :ok
      {kind, id, _ids} -> {:error, [{:unknown_id, kind, id}]}
    end
  end

  # The draft is only a carrier for the rule helpers: nothing is stored.
  defp draft(adventure_id, picks, rules) do
    base = base_stats(rules, picks.class, leanings(picks))
    race_picks = race_picks(rules, picks.people, base)

    draft = %Draft{
      adventure_id: adventure_id,
      seed_key: picks.seed_key,
      name: name(rules, picks.name),
      race: picks.people,
      class: picks.class,
      occupation: picks.origin,
      base_stats: base,
      race_picks: race_picks
    }

    %{draft | skills: Skills.suggested(draft, rules, final_stats(rules, draft))}
  end

  defp context(draft, rules) do
    %Context{
      draft: draft,
      rules: rules,
      points_spent: draft.base_stats |> Map.values() |> Enum.sum(),
      modifiers: modifiers(rules, draft),
      final_stats: final_stats(rules, draft),
      skill_errors: Skills.errors(draft, rules),
      skill_levels: Skills.levels(draft, rules),
      skill_points_spent: Skills.points_spent(draft, rules)
    }
  end

  defp name(rules, name) do
    name
    |> String.trim()
    |> String.replace(~r/\s+/u, " ")
    |> String.slice(0, rules["creation"]["name_max_length"])
  end

  # The suggested base plus the class's leanings, then the GM's leanings, within
  # the range and the budget (`Derive.Leaned`).
  defp base_stats(rules, class, leanings) do
    %{"suggested_base" => base, "point_buy" => %{"budget" => budget, "min" => lo, "max" => hi}} =
      rules["creation"]

    class_leanings = rules["labels"]["classes"][class]["stats"]
    canon = Map.new(@stats, &{&1, base + Map.get(class_leanings, &1, 0)})
    Leaned.base(canon, leanings, {budget, lo, hi})
  end

  # A race with a stat choice puts it on the highest base stats (stat order breaks ties).
  defp race_picks(rules, race, base) do
    case Options.race_choice(rules["creation"], race) do
      nil ->
        []

      %{"count" => count, "from" => from} ->
        from
        |> Enum.sort_by(&{-Map.get(base, &1, 0), index(&1)})
        |> Enum.take(count)
        |> Enum.sort_by(&index/1)
    end
  end

  defp modifiers(rules, %Draft{race: race, race_picks: picks}) do
    fixed = rules["labels"]["races"][race]["stats"]

    case Options.race_choice(rules["creation"], race) do
      nil ->
        fixed

      %{"amount" => amount, "replaces" => replaces} ->
        without = Map.merge(fixed, replaces, fn _stat, value, replaced -> value - replaced end)

        Enum.reduce(picks, without, fn stat, acc ->
          Map.update(acc, stat, amount, &(&1 + amount))
        end)
    end
  end

  defp final_stats(rules, %Draft{base_stats: base} = draft) do
    modifiers = modifiers(rules, draft)
    Map.new(@stats, &{&1, Map.get(base, &1, 0) + Map.get(modifiers, &1, 0)})
  end

  defp index(stat), do: Enum.find_index(@stats, &(&1 == stat))
end
