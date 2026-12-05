defmodule TalesForge.CharacterCreation.Derive do
  @moduledoc """
  The character a creation draft's parts stand for, as a pure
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
  * **The player's tweaks** (`picks.adjustments`,
    `TalesForge.CharacterCreation.Adjustments`) come last: stat raises and
    lowers on the base after the race picks (a raise spends a point left of
    the budget), OCEAN nudges after the
    leanings. A step that does not hold now is parked, not applied
    (`sheet/2` says which, and why).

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

  alias TalesForge.CharacterCreation.{
    Adjustments,
    Checks,
    Context,
    Draft,
    Leanings,
    Sheet,
    Skills
  }

  alias TalesForge.CharacterCreation.Adjustments.Steps
  alias TalesForge.CharacterCreation.Derive.{Leaned, Stats}

  @type picks :: %{
          required(:people) => String.t(),
          required(:class) => String.t(),
          required(:origin) => String.t(),
          required(:name) => String.t(),
          required(:seed_key) => String.t(),
          optional(:leanings) => Leanings.t(),
          optional(:adjustments) => Adjustments.t() | [Adjustments.tweak()]
        }

  @type error :: {atom(), String.t()} | {:unknown_id, String.t(), term()}

  @doc "The legal character for `picks` in `adventure_id`, or why there is none."
  @spec character(String.t(), picks()) :: {:ok, map()} | {:error, [error()]}
  def character(adventure_id, %{} = picks) do
    with {:ok, sheet, _dropped} <- sheet(adventure_id, picks), do: {:ok, sheet}
  end

  @doc """
  Like `character/2`, and also the steps of the player's tweaks
  (`picks.adjustments`) that are parked because they do not hold now
  (`TalesForge.CharacterCreation.Adjustments`).
  """
  @spec sheet(String.t(), picks()) ::
          {:ok, map(), [Adjustments.parked()]} | {:error, [error()]}
  def sheet(adventure_id, %{} = picks) when is_binary(adventure_id) do
    rules = CC.rules(adventure_id)

    with :ok <- known(rules, picks) do
      {draft, dropped_stats} = draft(adventure_id, picks, rules)
      ctx = context(draft, rules)

      case Checks.errors(ctx) do
        [] -> finish(ctx, picks, dropped_stats)
        errors -> {:error, errors}
      end
    end
  end

  @doc """
  The budget of `picks` after the player's raises and lowers: the points left
  (negative when overspent; not checked here) and, for each stat, why a raise
  or a lower does not hold now (`nil` when it does).
  """
  @spec budget(String.t(), picks()) :: %{
          left: integer(),
          raise: %{String.t() => Adjustments.reason() | nil},
          lower: %{String.t() => Adjustments.reason() | nil}
        }
  def budget(adventure_id, %{} = picks) when is_binary(adventure_id) do
    rules = CC.rules(adventure_id)
    {draft, _parked} = draft(adventure_id, picks, rules)
    limits = Stats.limits(rules, draft)
    stats = Map.keys(draft.base_stats)

    blocks = fn kind ->
      Map.new(stats, &{&1, Steps.blocked({kind, &1}, draft.base_stats, limits)})
    end

    %{
      left: elem(limits, 2) - (draft.base_stats |> Map.values() |> Enum.sum()),
      raise: blocks.(:raise),
      lower: blocks.(:lower)
    }
  end

  defp finish(ctx, picks, dropped_stats) do
    sheet = Sheet.build(ctx, CC.slug(ctx.draft.name))
    leaned = Leaned.ocean(sheet["ocean"], leanings(picks))
    {ocean, dropped_nudges} = Adjustments.nudges(leaned, Leaned.range(), adjustments(picks))
    {:ok, %{sheet | "ocean" => ocean}, dropped_stats ++ dropped_nudges}
  end

  defp leanings(picks), do: Map.get(picks, :leanings) || %{}

  defp adjustments(picks), do: Adjustments.new(Map.get(picks, :adjustments))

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

  # The draft is only a carrier for the rule helpers: nothing is stored. The
  # race picks follow the leaned base; the player's raises and lowers come after them.
  defp draft(adventure_id, picks, rules) do
    base = Stats.base(rules, picks.class, leanings(picks))

    leaned = %Draft{
      adventure_id: adventure_id,
      seed_key: picks.seed_key,
      name: name(rules, picks.name),
      race: picks.people,
      class: picks.class,
      occupation: picks.origin,
      base_stats: base,
      race_picks: Stats.race_picks(rules, picks.people, base)
    }

    {draft, dropped} = Stats.adjusted(rules, leaned, adjustments(picks))
    {%{draft | skills: Skills.suggested(draft, rules, Stats.final(rules, draft))}, dropped}
  end

  defp context(draft, rules) do
    %Context{
      draft: draft,
      rules: rules,
      points_spent: draft.base_stats |> Map.values() |> Enum.sum(),
      modifiers: Stats.modifiers(rules, draft),
      final_stats: Stats.final(rules, draft),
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
end
