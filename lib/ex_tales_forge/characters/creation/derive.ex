defmodule TalesForge.Characters.Creation.Derive do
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
  of the adventure's rules (the same ids as `TalesForge.World.Adventures.Canon`).

  * **Stats.** The class's leanings on the suggested base, then the GM's
    `TalesForge.Characters.Creation.Leanings` (`strong` / `weak`), kept within
    the point-buy range and budget (`creation.json` `point_buy`; see
    `TalesForge.Characters.Creation.Derive.Leaned`), then the race modifiers. A
    race with a choice (Human: two stats) puts it on the two highest base stats.
  * **Skills.** The class package, the race bonus and the origin as free
    levels, then the suggested spread of the skill budget
    (`TalesForge.Characters.Creation.Skills`).
  * **OCEAN, Maslow, concerns, coins.** `TalesForge.Characters.Defaults.derive/3`
    from the race, class and origin, with the seed `seed_key`, then the GM's
    `higher` / `lower` leanings on OCEAN. The same picks, leanings and key give
    the same character.
  * **The player's tweaks** (`picks.adjustments`,
    `TalesForge.Characters.Creation.Adjustments`) come last: stat raises and
    lowers on the base after the race picks (a raise spends a point left of
    the budget), OCEAN nudges after the
    leanings. A step that does not hold now is parked, not applied
    (`sheet/2` says which, and why).

  The result is the shape of a pack character file, ready for
  `TalesForge.Game.Sessions.create_session/1`. Before it returns, it passes the
  checks of `TalesForge.Characters.Creation.Checks` (point-buy budget, stat
  range, race picks, skill budget, signature skills, at least 5 skills and a
  name), so a character that is not legal comes back as `{:error, errors}`.

  It does not use the step-by-step draft functions of
  `TalesForge.Characters.Creation` (`new/2`, `choose_*`, `set_*`, `finalize/1`).
  It reads the rules through `TalesForge.Characters.Creation.rules/1` and the
  name through `TalesForge.Characters.Creation.slug/1`.
  """

  alias TalesForge.Characters.Creation, as: CC

  alias TalesForge.Characters.Creation.{
    Adjustments,
    Checks,
    Context,
    Draft,
    Leanings,
    Sheet,
    Skills
  }

  alias TalesForge.Characters.Creation.Derive.{Budget, Leaned, Stats}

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
  (`TalesForge.Characters.Creation.Adjustments`).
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
  The budget of `picks` after the player's raises and lowers
  (`TalesForge.Characters.Creation.Derive.Budget`).
  """
  @spec budget(String.t(), picks()) :: Budget.t()
  def budget(adventure_id, %{} = picks) when is_binary(adventure_id) do
    rules = CC.rules(adventure_id)
    {draft, _parked} = draft(adventure_id, picks, rules)
    Budget.of(draft.base_stats, Stats.limits(rules, draft))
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

defmodule TalesForge.Characters.Creation.Derive.Budget do
  @moduledoc """
  The point-buy budget of a creation draft after the player's raises and
  lowers (`TalesForge.Characters.Creation.Derive.budget/2`): the points left and,
  for each stat, why a raise or a lower does not hold now.
  """

  alias TalesForge.Characters.Creation.Adjustments
  alias TalesForge.Characters.Creation.Adjustments.Steps

  @type t :: %{
          left: integer(),
          raise: %{String.t() => Adjustments.reason() | nil},
          lower: %{String.t() => Adjustments.reason() | nil}
        }

  @doc """
  The budget of `base` stats under `limits` (`Steps.limits/0`). `left` is
  negative when overspent; it is not checked here.
  """
  @spec of(map(), Steps.limits()) :: t()
  def of(base, {_modifiers, _range, budget} = limits) do
    %{
      left: budget - (base |> Map.values() |> Enum.sum()),
      raise: blocks(:raise, base, limits),
      lower: blocks(:lower, base, limits)
    }
  end

  defp blocks(kind, base, limits),
    do: Map.new(base, fn {stat, _v} -> {stat, Steps.blocked({kind, stat}, base, limits)} end)
end

defmodule TalesForge.Characters.Creation.Derive.Leaned do
  @moduledoc """
  How `TalesForge.Characters.Creation.Derive` turns the GM's
  `TalesForge.Characters.Creation.Leanings` into numbers, as pure functions.

  * **Stats.** The base (the suggested base plus the class's canon leanings)
    moves two points for a `strong` stat and two down for a `weak` one, within
    the point-buy range. When the points are over the budget, the highest stat
    comes down one at a time, an unleaned or weak stat before a strong one.
    The budget is a maximum: points left unspent stay unspent.
  * **OCEAN.** Each trait moves two points for `higher` or `lower`, within the
    range the derived OCEAN uses (`range/0`, 1 to 10; the stored character
    allows 0 to 10).
  """

  alias TalesForge.Characters.Creation.Leanings

  @stats ~w(STR DEX CON INT WIS CHA)
  @step 2
  @ocean_lo 1
  @ocean_hi 10

  @doc "The range of a derived OCEAN trait."
  @spec range() :: {pos_integer(), pos_integer()}
  def range, do: {@ocean_lo, @ocean_hi}

  @doc """
  The point-buy base for `canon` (stat => value, the suggested base plus the
  class's leanings) with `leanings`, in `lo..hi` and within `budget`.
  """
  @spec base(%{String.t() => integer()}, Leanings.t(), {integer(), integer(), integer()}) ::
          %{String.t() => integer()}
  def base(canon, leanings, {budget, lo, hi}) do
    @stats
    |> Map.new(&{&1, clamp(Map.fetch!(canon, &1) + stat_step(leanings, &1), lo, hi)})
    |> fit(leanings, {budget, lo})
  end

  defp stat_step(leanings, stat) do
    case Leanings.stat(leanings, stat) do
      :strong -> @step
      :weak -> -@step
      nil -> 0
    end
  end

  defp fit(stats, leanings, {budget, lo} = limits) do
    if Enum.sum(Map.values(stats)) <= budget do
      stats
    else
      {stat, _value} =
        stats
        |> Enum.filter(fn {_stat, value} -> value > lo end)
        |> Enum.max_by(fn {stat, value} -> {keep(leanings, stat), value, -index(stat)} end)

      stats |> Map.update!(stat, &(&1 - 1)) |> fit(leanings, limits)
    end
  end

  # Lower is cut first: a strong stat is the last to come down.
  defp keep(leanings, stat), do: if(Leanings.stat(leanings, stat) == :strong, do: 0, else: 1)

  @doc "The derived OCEAN with `leanings`, within `range/0`."
  @spec ocean(%{String.t() => integer()}, Leanings.t()) :: %{String.t() => integer()}
  def ocean(ocean, leanings) do
    Map.new(ocean, fn {trait, value} ->
      step =
        case Map.get(leanings, trait) do
          :higher -> @step
          :lower -> -@step
          nil -> 0
        end

      {trait, clamp(value + step, @ocean_lo, @ocean_hi)}
    end)
  end

  defp clamp(value, lo, hi), do: value |> max(lo) |> min(hi)
  defp index(stat), do: Enum.find_index(@stats, &(&1 == stat))
end

defmodule TalesForge.Characters.Creation.Derive.Stats do
  @moduledoc """
  The stats of `TalesForge.Characters.Creation.Derive`, as pure functions of the
  creation rules (`TalesForge.Characters.Creation.rules/1`): the point-buy base
  with the class's and the GM's leanings (`Derive.Leaned`), the race picks and
  modifiers, the player's raises and lowers (`TalesForge.Characters.Creation.Adjustments`)
  and the final stats.
  """

  alias TalesForge.Characters.Creation.{Adjustments, Draft, Options}
  alias TalesForge.Characters.Creation.Derive.Leaned

  @stats ~w(STR DEX CON INT WIS CHA)

  # The suggested base plus the class's leanings, then the GM's leanings, within
  # the range and the budget (`Derive.Leaned`).
  @doc "The point-buy base for `class` with the GM's `leanings`."
  def base(rules, class, leanings) do
    %{"suggested_base" => base, "point_buy" => %{"budget" => budget, "min" => lo, "max" => hi}} =
      rules["creation"]

    class_leanings = rules["labels"]["classes"][class]["stats"]
    canon = Map.new(@stats, &{&1, base + Map.get(class_leanings, &1, 0)})
    Leaned.base(canon, leanings, {budget, lo, hi})
  end

  # A race with a stat choice puts it on the highest base stats (stat order breaks ties).
  @doc "The stats a race with a choice puts its bonus on: the highest of `base`."
  def race_picks(rules, race, base) do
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

  @doc "The race modifiers of `draft`, with its race picks."
  def modifiers(rules, %Draft{race: race, race_picks: picks}) do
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

  @doc "The final stats of `draft`: the base plus the race modifiers."
  def final(rules, %Draft{base_stats: base} = draft) do
    modifiers = modifiers(rules, draft)
    Map.new(@stats, &{&1, Map.get(base, &1, 0) + Map.get(modifiers, &1, 0)})
  end

  @doc """
  `draft` with the player's net raises and lowers on its base (the rule is in
  `TalesForge.Characters.Creation.Adjustments`), and the parked steps.
  """
  @spec adjusted(map(), Draft.t(), Adjustments.t()) :: {Draft.t(), [Adjustments.parked()]}
  def adjusted(rules, %Draft{} = draft, adjustments) do
    {base, dropped} = Adjustments.stats(draft.base_stats, limits(rules, draft), adjustments)
    {%{draft | base_stats: base}, dropped}
  end

  @doc "The race modifiers, the `{lo, hi}` range and the budget of `draft` (`Adjustments.Steps.limits/0`)."
  @spec limits(map(), Draft.t()) :: Adjustments.Steps.limits()
  def limits(rules, %Draft{} = draft) do
    %{"budget" => budget, "min" => lo, "max" => hi} = rules["creation"]["point_buy"]
    {modifiers(rules, draft), {lo, hi}, budget}
  end

  defp index(stat), do: Enum.find_index(@stats, &(&1 == stat))
end

defmodule TalesForge.Characters.Creation.Points do
  @moduledoc """
  The points left of a creation draft after the player's raises and lowers,
  and what each stat's + and − may do now (`TalesForge.Characters.Creation.Derive.Budget`).
  """

  alias TalesForge.Characters.Creation.{Adjustments, Derive, Draft, LiveSheet}

  @doc "The budget of `draft` after its tweaks, or `nil` before the core is set."
  @spec of(Draft.t()) :: Derive.Budget.t() | nil
  def of(draft) do
    draft = %{draft | adjustments: Adjustments.new(draft.adjustments)}

    case LiveSheet.picks(draft) do
      %{} = picks -> Derive.budget(draft.adventure_id, picks)
      _ -> nil
    end
  end
end

defmodule TalesForge.Characters.Creation.LiveSheet do
  @moduledoc """
  The numbers a creation draft stands for while the talk goes on: what
  `TalesForge.Characters.Creation.Derive` makes of its parts
  (`TalesForge.Characters.Creation.Parts`: the ids and leanings, whoever set them).
  The page shows them, and `TalesForge.Characters.Creation.Begin` makes the
  character from the same picks, so the page and the character agree.

  Until the people, class and origin are set: no picks and no sheet. The player's tweaks on the
  page (`Draft.adjustments`) are part of the picks.
  """

  alias TalesForge.Characters.Creation.{Derive, Parts}

  @doc "What `Derive.character/2` needs for the draft (`Parts.picks/1`), or `nil` until its people, class and origin are set."
  @spec picks(map()) :: Derive.picks() | nil
  defdelegate picks(draft), to: Parts

  @doc "The derived character for the draft, or `nil` before the core is set (or if it is not legal)."
  @spec sheet(map()) :: map() | nil
  def sheet(draft) do
    with %{} = picks <- picks(draft),
         {:ok, sheet} <- Derive.character(draft.adventure_id, picks) do
      sheet
    else
      _ -> nil
    end
  end
end

defmodule TalesForge.Characters.Creation.Tweaked do
  @moduledoc """
  A creation draft with the player's tweaks on the page
  (`TalesForge.Characters.Creation.Adjustments`): its derived character and the
  steps that are parked because a later answer changed the leanings, the
  people or the class. Parked steps stay on the draft and are tried again
  on every derive. The numbers are `TalesForge.Characters.Creation.LiveSheet`'s.
  """

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.{Adjustments, Derive, Draft, LiveSheet}

  @doc """
  The draft (its tweaks net), its derived character (`nil` before
  agreement) and the parked steps.
  """
  @spec settle(Draft.t()) :: {Draft.t(), map() | nil, [Adjustments.parked()]}
  def settle(draft) do
    draft = %{draft | adjustments: Adjustments.new(draft.adjustments)}

    with %{} = picks <- LiveSheet.picks(draft),
         {:ok, sheet, parked} <- Derive.sheet(draft.adventure_id, picks) do
      {draft, sheet, parked}
    else
      _ -> {draft, nil, []}
    end
  end

  @doc "The range of a base and a final stat in `adventure_id` (the point-buy `min` and `max`)."
  @spec stat_range(String.t()) :: {integer(), integer()}
  def stat_range(adventure_id) do
    %{"min" => lo, "max" => hi} = CC.rules(adventure_id)["creation"]["point_buy"]
    {lo, hi}
  end
end
