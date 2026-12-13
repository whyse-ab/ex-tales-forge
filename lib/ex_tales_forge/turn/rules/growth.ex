defmodule TalesForge.Turn.Rules.Progression.RestAcc do
  @moduledoc false

  # The running long rest (TalesForge.Turn.Rules.Progression.resolve_rest/3): the
  # character so far, the attempts and the pending skills in order, and the
  # injected rolls left.
  defstruct char: %{}, attempts: [], pending: [], rolls: %{}
end

defmodule TalesForge.Turn.Rules.Progression do
  @moduledoc """
  Skill growth: you learn from failure, only in the
  skill you failed, and it sinks in while you sleep (decisions 2026-10-09,
  `docs/decisions.md`, superseding the 2026-10-07 "LP spent
  every turn" rule).

  - **Earning:** a failed or partial roll banks one improvement chance (1 LP)
    for that exact skill (`TalesForge.Turn.Rules.Mechanics`). A success banks
    nothing, and nothing spills to other skills. The linked stat adds no LP.
  - **When:** banked LP are resolved on a long rest, a wait of
    `long_rest_hours` (6) hours or more such as sleep (`long_rest?/1`), not at
    the end of each turn (`resolve_rest/3`, called by
    `TalesForge.Turn.Processor`).
  - **Higher levels need more failures:** one improvement roll costs
    `lp_per_roll/1` banked LP, `ceil(level / 3)` (at least 1): 1 LP up to
    level 15, 2 up to 30, 3 up to 45, 4 up to 60 and so on.
  - **The roll:** 1d100; the skill gains 1d6+1 when the roll is **at least 51 and
    at least the skill's level** (`improves?/3`), a chance of
    `(101 − max(level, 51)) / 100`: at most 50%, 1% at 100, nothing past 100
    without a trainer.
  - **At most one success per skill per night, and nothing carries over:** the rolls
    stop at the first success, and every banked LP of that skill is then gone,
    whether a roll succeeded, all failed, or the LP were too few for one roll.
  - **Reflection from level 50 (`reflection_level`):** a skill at that level or
    higher is only resolved on a rest where the character reflected on it,
    practised or studied it, or trained it with a trainer since the last long
    rest (`TalesForge.Turn.Rules.Reflection`). Otherwise its LP **stay banked** (the
    one case where LP carry over) and the skill is reported as needing
    reflection, for the GM's note.
  - **Physical skills improve right away (decision 2026-10-09, ~16:04):** the
    skills in `immediate_skills/0` (melee, ranged and unarmed combat, dodge,
    climbing, lockpicking) are resolved at the end of the turn of the failure
    (`resolve_turn/3`) with the same LP-per-roll cost, roll and reflection
    gate. They too gain **at most once per long-rest cycle**: once one improves,
    it is listed in the character's `"improved_since_rest"` and any LP it banks
    are dropped until the next long rest, so it cannot be spammed. LP too few
    for a roll wait for more failures within the cycle; the long rest then
    clears them like any other skill's.
  - **Trainers:** a training session is one **free** attempt (no LP) with
    **+25** on the roll (`train/3`), paid for in coin and days
    (`TalesForge.Turn.Rules.Train`).

  The numbers (`attempt_floor`, `lp_per_roll_divisor`, `reflection_level`,
  `long_rest_hours`) are in `config/config.exs` under
  `config :ex_tales_forge, TalesForge.Turn.Rules.Progression`.

  Every roll is one entry in the turn's `mechanical_resolution["improvements"]`
  (`skill`, `roll`, `raw_skill`, `improved`, `lp_spent`, plus `lp_cleared` on
  the last roll of a skill and `bonus` for a trainer), which
  the playtest runner (`TalesForge.Ops.Playtest`) counts per run.
  """

  alias TalesForge.Coerce
  alias TalesForge.Turn.Rules.Mechanics
  alias TalesForge.Turn.Rules.Progression.RestAcc
  alias TalesForge.World.Clock

  @trainer_bonus 25

  defmodule Run do
    @moduledoc false
    # The rolls one skill gets: `left` more, each costing `cost` LP.
    defstruct [:skill, :left, :cost]
  end

  defmodule Attempt do
    @moduledoc false
    # One improvement roll: the d100 `roll`, an injected `gain` (or nil) and
    # the `bonus` on the roll.
    defstruct [:skill, :roll, :gain, bonus: 0]
  end

  @defaults [
    attempt_floor: 51,
    lp_per_roll_divisor: 15,
    reflection_level: 50,
    long_rest_hours: 6,
    gain_die: 6,
    gain_flat: 1,
    skill_cap: 100
  ]

  # Skills resolved at the end of the turn of the failure instead of waiting
  # for sleep: the physical ones (decision 2026-10-09, ~16:04).
  @immediate_skills ~w(climbing dodge lockpicking melee_combat ranged_combat unarmed_combat)

  @typedoc "A character sheet map (string keys, as in `world_state[\"character\"]`)."
  @type character :: map()

  @typedoc "One improvement attempt, as stored in the turn's `improvements`."
  @type attempt :: %{required(String.t()) => term()}

  @typedoc """
  Injected d100 results for tests, per skill: one integer for every attempt, or
  a list used in order (then random once it runs out).
  """
  @type rolls :: %{optional(String.t()) => roll() | [roll()]}

  @typedoc "A d100 result, or `{roll, gain}` to fix the improvement gain in tests."
  @type roll :: 1..100 | {1..100, pos_integer() | nil}

  @typedoc "What a rest did: the updated sheet, its rolls, and skills that need reflection."
  @type rest_result :: {character(), [attempt()], [String.t()]}

  @doc """
  A growth setting from `config :ex_tales_forge, TalesForge.Turn.Rules.Progression`
  (`:attempt_floor`, `:lp_per_roll_divisor`, `:reflection_level`,
  `:long_rest_hours`).

      iex> TalesForge.Turn.Rules.Progression.setting(:reflection_level)
      50
  """
  @spec setting(atom()) :: pos_integer()
  def setting(key) when is_atom(key) do
    :ex_tales_forge
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(key, Keyword.fetch!(@defaults, key))
  end

  @doc """
  The chance that one roll raises a skill at `level`:
  `(101 − max(level, 51)) / 100`, between 0 and 0.5.

      iex> Enum.map([0, 50, 51, 55, 95, 100, 101], &TalesForge.Turn.Rules.Progression.success_chance/1)
      [0.5, 0.5, 0.5, 0.46, 0.06, 0.01, 0.0]
  """
  @spec success_chance(integer()) :: float()
  def success_chance(level) when is_integer(level),
    do:
      ((101 - max(level, setting(:attempt_floor))) / 100)
      |> max(0.0)
      |> min(1.0)
      |> Float.round(4)

  @doc """
  Whether a roll raises the skill: `roll + bonus` must reach both the floor of
  51 and the skill's level, so no roll is a sure thing.

      iex> TalesForge.Turn.Rules.Progression.improves?(51, 0)
      true
      iex> TalesForge.Turn.Rules.Progression.improves?(50, 0)
      false
      iex> TalesForge.Turn.Rules.Progression.improves?(60, 65)
      false
      iex> TalesForge.Turn.Rules.Progression.improves?(75, 100, 25)
      true
  """
  @spec improves?(integer(), integer(), integer()) :: boolean()
  def improves?(roll, level, bonus \\ 0)
      when is_integer(roll) and is_integer(level) and is_integer(bonus),
      do: roll + bonus >= max(level, setting(:attempt_floor))

  @doc """
  The lowest roll (with any trainer bonus) that can raise a skill.

      iex> TalesForge.Turn.Rules.Progression.attempt_floor()
      51
  """
  @spec attempt_floor() :: pos_integer()
  def attempt_floor, do: setting(:attempt_floor)

  @doc """
  Banked LP one improvement roll costs at `level`: `ceil(level / 15)`, at least 1.

      iex> Enum.map([0, 15, 16, 30, 31, 50, 65, 80, 95], &TalesForge.Turn.Rules.Progression.lp_per_roll/1)
      [1, 1, 2, 2, 3, 4, 5, 6, 7]
  """
  @spec lp_per_roll(integer()) :: pos_integer()
  def lp_per_roll(level) when is_integer(level) do
    divisor = setting(:lp_per_roll_divisor)
    max(1, div(level + divisor - 1, divisor))
  end

  @doc """
  Whether a skill at `level` needs reflection before it can grow.

      iex> {TalesForge.Turn.Rules.Progression.needs_reflection?(49), TalesForge.Turn.Rules.Progression.needs_reflection?(50)}
      {false, true}
  """
  @spec needs_reflection?(integer()) :: boolean()
  def needs_reflection?(level) when is_integer(level), do: level >= setting(:reflection_level)

  @doc """
  Whether a pause of `ticks` world ticks is a long rest (sleep, or a wait of
  six hours or more), the moment banked LP are resolved.

      iex> TalesForge.Turn.Rules.Progression.long_rest?(32)
      true
      iex> TalesForge.Turn.Rules.Progression.long_rest?(4)
      false
  """
  @spec long_rest?(integer()) :: boolean()
  def long_rest?(ticks) when is_integer(ticks),
    do: ticks >= setting(:long_rest_hours) * Clock.ticks_per_hour()

  @doc """
  The skills resolved at the end of the turn of the failure instead of on a
  long rest: the physical ones. Every other skill waits for sleep.

      iex> TalesForge.Turn.Rules.Progression.immediate_skills()
      ["climbing", "dodge", "lockpicking", "melee_combat", "ranged_combat", "unarmed_combat"]
  """
  @spec immediate_skills() :: [String.t()]
  def immediate_skills, do: @immediate_skills

  @doc """
  The bonus a trainer adds to the attempt roll.

      iex> TalesForge.Turn.Rules.Progression.trainer_bonus()
      25
  """
  @spec trainer_bonus() :: pos_integer()
  def trainer_bonus, do: @trainer_bonus

  @doc """
  Resolves the banked LP of every skill on a long rest, skill by skill
  (alphabetical). Per skill: `div(lp, lp_per_roll(level))` rolls, stopping at
  the first success (+1); then all of the skill's LP are cleared, success or
  not. A skill at `reflection_level` or above that is not in
  `opts[:reflected]` keeps its LP and is returned in the third element.
  `opts[:only]` limits the rest to those skills.

      iex> character = %{"skills" => %{"climbing" => 25}, "learning_points" => %{"climbing" => 5.0}}
      iex> {rested, attempts, []} =
      ...>   TalesForge.Turn.Rules.Progression.resolve_rest(character, %{"climbing" => [3, {55, 5}]})
      iex> {rested["skills"]["climbing"], rested["learning_points"]["climbing"]}
      {30, 0.0}
      iex> Enum.map(attempts, &{&1["roll"], &1["improved"], &1["lp_spent"]})
      [{3, false, 2}, {55, true, 2}]
      iex> List.last(attempts)["lp_cleared"]
      1
  """
  @spec resolve_rest(character(), rolls(), keyword()) :: rest_result()
  def resolve_rest(character, rolls \\ %{}, opts \\ [])
      when is_map(character) and is_map(rolls) and is_list(opts) do
    reflected = Keyword.get(opts, :reflected, [])

    %RestAcc{char: char, attempts: attempts, pending: pending} =
      character
      |> rest_skills(Keyword.get(opts, :only))
      |> Enum.reduce(%RestAcc{char: character, rolls: rolls}, &rest_step(&1, &2, reflected))

    {char, attempts, pending}
  end

  # The skills with banked LP (of `only`, when given), alphabetical.
  defp rest_skills(character, only) do
    character
    |> Map.get("learning_points", %{})
    |> Enum.filter(fn {skill, lp} -> to_float(lp) > 0.0 and (is_nil(only) or skill in only) end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  defp rest_step(skill, %RestAcc{char: char} = acc, reflected) do
    if needs_reflection?(char |> get_in(["skills", skill]) |> Coerce.to_int(0)) and
         skill not in reflected do
      %{acc | pending: acc.pending ++ [skill]}
    else
      {char, attempts, rolls} = resolve_skill(char, skill, acc.rolls)
      %{acc | char: char, attempts: acc.attempts ++ attempts, rolls: rolls}
    end
  end

  @doc """
  End of an ordinary turn (not a long rest): resolves the banked LP of the
  immediate (physical) skills right away. Per skill, in alphabetical order:

  - already improved since the last long rest (`"improved_since_rest"`): its
    LP are dropped, no roll (at most one success per skill per long-rest cycle);
  - at `reflection_level` or above and not in `opts[:reflected]`: nothing
    happens, its LP stay banked for the rest;
  - otherwise `div(lp, lp_per_roll(level))` rolls, stopping at the first
    success. On a success the skill gains +1, all its LP are cleared and it
    joins `"improved_since_rest"`. If no roll succeeds, the spent LP are gone
    and the remainder (too few for a roll) stays banked for later this cycle.

      iex> character = %{"skills" => %{"climbing" => 25}, "learning_points" => %{"climbing" => 3.0}}
      iex> {now, attempts} = TalesForge.Turn.Rules.Progression.resolve_turn(character, %{"climbing" => [{60, 4}]})
      iex> {now["skills"]["climbing"], now["learning_points"]["climbing"], now["improved_since_rest"]}
      {29, 0.0, ["climbing"]}
      iex> Enum.map(attempts, &{&1["roll"], &1["improved"], &1["lp_spent"], &1["lp_cleared"]})
      [{60, true, 2, 1}]
      iex> {again, []} = TalesForge.Turn.Rules.Progression.resolve_turn(put_in(now, ["learning_points", "climbing"], 4.0))
      iex> {again["skills"]["climbing"], again["learning_points"]["climbing"]}
      {29, 0.0}
  """
  @spec resolve_turn(character(), rolls(), keyword()) :: {character(), [attempt()]}
  def resolve_turn(character, rolls \\ %{}, opts \\ [])
      when is_map(character) and is_map(rolls) and is_list(opts) do
    character
    |> turn_skills(Keyword.get(opts, :reflected, []))
    |> Enum.reduce({character, [], rolls}, fn skill, {char, acc, rolls} ->
      {char, attempts, rolls} = resolve_now(char, skill, rolls)
      {char, acc ++ attempts, rolls}
    end)
    |> then(fn {char, attempts, _rolls} -> {char, attempts} end)
  end

  @doc """
  The banked LP a character holds, per skill (whole LP only).

      iex> TalesForge.Turn.Rules.Progression.banked(%{"learning_points" => %{"stealth" => 2.5, "climbing" => 0.5}})
      %{"stealth" => 2}
  """
  @spec banked(character()) :: %{String.t() => pos_integer()}
  def banked(character) when is_map(character) do
    character
    |> Map.get("learning_points", %{})
    |> Enum.map(fn {skill, lp} -> {skill, lp |> to_float() |> trunc()} end)
    |> Enum.filter(fn {_skill, n} -> n > 0 end)
    |> Map.new()
  end

  @doc """
  One training session: a free attempt (no LP spent) with the trainer bonus on
  the roll. Whether the session may happen at all (trainer present, skill gap,
  fee, vitality) is `TalesForge.Turn.Rules.Train.qualify/3`.

      iex> character = %{"skills" => %{"persuasion" => 60}, "learning_points" => %{}}
      iex> {trained, attempt} = TalesForge.Turn.Rules.Progression.train(character, "persuasion", %{"persuasion" => {35, 3}})
      iex> {trained["skills"]["persuasion"], attempt["bonus"], attempt["lp_spent"]}
      {63, 25, 0}
  """
  @spec train(character(), String.t(), rolls()) :: {character(), attempt()}
  def train(character, skill, rolls \\ %{})
      when is_map(character) and is_binary(skill) and is_map(rolls) do
    {{roll, gain}, _rolls} = next_roll(rolls, skill)

    {updated, entry} =
      attempt(character, %Attempt{skill: skill, roll: roll, gain: gain, bonus: @trainer_bonus})

    {updated, entry |> Map.put("bonus", @trainer_bonus) |> Map.put("lp_spent", 0)}
  end

  # Rolls until the first success or until the LP run out, then clears every
  # LP of the skill: nothing carries over to the next night.
  defp resolve_skill(character, skill, rolls) do
    lp = character |> get_in(["learning_points", skill]) |> to_float() |> trunc()
    cost = character |> get_in(["skills", skill]) |> Coerce.to_int(0) |> lp_per_roll()

    {character, rolled, rolls} =
      roll_until_success(character, %Run{skill: skill, left: div(lp, cost), cost: cost}, rolls)

    {put_in(character, ["learning_points", skill], 0.0), mark_cleared(rolled, lp, cost), rolls}
  end

  # The immediate skills with banked LP that resolve this turn, alphabetical.
  defp turn_skills(character, reflected) do
    character
    |> Map.get("learning_points", %{})
    |> Enum.filter(fn {skill, lp} -> skill in @immediate_skills and to_float(lp) > 0.0 end)
    |> Enum.map(fn {skill, _lp} -> skill end)
    |> Enum.sort()
    |> Enum.reject(&awaits_reflection?(character, &1, reflected))
  end

  # A skill at the reflection level that was not reflected on keeps its LP
  # for the rest, unless it already improved this cycle (its LP are dropped).
  # Each skill's level and improved mark only change for that skill, so this
  # can be read before the turn's skills resolve.
  defp awaits_reflection?(character, skill, reflected) do
    level = character |> get_in(["skills", skill]) |> Coerce.to_int(0)

    skill not in Map.get(character, "improved_since_rest", []) and
      needs_reflection?(level) and skill not in reflected
  end

  # One immediate skill at the end of a turn (resolve_turn/3).
  defp resolve_now(character, skill, rolls) do
    if skill in Map.get(character, "improved_since_rest", []),
      do: {put_in(character, ["learning_points", skill], 0.0), [], rolls},
      else: roll_now(character, skill, rolls)
  end

  defp roll_now(character, skill, rolls) do
    lp = character |> get_in(["learning_points", skill]) |> to_float()
    cost = character |> get_in(["skills", skill]) |> Coerce.to_int(0) |> lp_per_roll()
    run = %Run{skill: skill, left: div(trunc(lp), cost), cost: cost}

    {character, rolled, rolls} = roll_until_success(character, run, rolls)

    if Enum.any?(rolled, & &1["improved"]) do
      {character |> put_in(["learning_points", skill], 0.0) |> mark_improved(skill),
       mark_cleared(rolled, trunc(lp), cost), rolls}
    else
      {put_in(character, ["learning_points", skill], lp - cost * length(rolled)), rolled, rolls}
    end
  end

  defp mark_improved(character, skill) do
    already = Map.get(character, "improved_since_rest", [])
    Map.put(character, "improved_since_rest", Enum.sort(Enum.uniq([skill | already])))
  end

  # The last roll of a skill records the LP left over and cleared with it.
  defp mark_cleared([], _lp, _cost), do: []

  defp mark_cleared(rolled, lp, cost),
    do: List.update_at(rolled, -1, &Map.put(&1, "lp_cleared", lp - cost * length(rolled)))

  defp roll_until_success(character, %Run{left: 0}, rolls), do: {character, [], rolls}

  defp roll_until_success(character, %Run{skill: skill, cost: cost} = run, rolls) do
    {{roll, gain}, rolls} = next_roll(rolls, skill)
    {updated, result} = attempt(character, %Attempt{skill: skill, roll: roll, gain: gain})
    entry = Map.put(result, "lp_spent", cost)

    if entry["improved"] do
      {updated, [entry], rolls}
    else
      {updated, more, rolls} = roll_until_success(updated, %{run | left: run.left - 1}, rolls)
      {updated, [entry | more], rolls}
    end
  end

  defp attempt(character, %Attempt{skill: skill, roll: roll, gain: gain, bonus: bonus}) do
    level = character |> get_in(["skills", skill]) |> Coerce.to_int(0)
    improved = improves?(roll, level, bonus)
    gain = if improved, do: gain || improvement_gain(), else: 0
    new_level = min(setting(:skill_cap), level + gain)

    updated = sheet(character, skill, if(improved, do: new_level))

    # The sheet shows the effective level (with the stat bonus or the
    # untrained floor), so the entry also has it before and after (QA
    # 2026-10-15: "melee combat +5 (5 to 10)" while the sheet went 10% to 15%).
    entry =
      %{"skill" => skill, "roll" => roll, "raw_skill" => level, "improved" => improved}
      |> then(&if improved, do: Map.put(&1, "gain", new_level - level), else: &1)
      |> then(
        &if improved, do: Map.merge(&1, effective_change(character, updated, skill)), else: &1
      )

    {updated, entry}
  end

  # The sheet with both maps present and, after a success, the new level.
  defp sheet(character, skill, new_level) do
    character
    |> Map.put_new("skills", %{})
    |> Map.put_new("learning_points", %{})
    |> then(&if new_level, do: put_in(&1, ["skills", skill], new_level), else: &1)
  end

  defp effective_change(before, after_attempt, skill) do
    %{
      "effective_before" => Mechanics.effective_level(before, skill),
      "effective_after" => Mechanics.effective_level(after_attempt, skill)
    }
  end

  @doc """
  Points a successful improvement adds: `1d6 + 1` (2 to 7). The skill never
  passes `skill_cap` (100). Tests inject `{roll, gain}` pairs as rolls.
  """
  @spec improvement_gain() :: pos_integer()
  def improvement_gain,
    do: :rand.uniform(setting(:gain_die)) + setting(:gain_flat)

  # An injected roll is a d100 result or a `{roll, gain}` pair.
  defp next_roll(rolls, skill) do
    case Map.get(rolls, skill) do
      [roll | rest] -> {pair(roll), Map.put(rolls, skill, rest)}
      roll when is_integer(roll) or is_tuple(roll) -> {pair(roll), rolls}
      _ -> {{:rand.uniform(100), nil}, rolls}
    end
  end

  defp pair({roll, gain}) when is_integer(roll), do: {roll, gain}
  defp pair(roll) when is_integer(roll), do: {roll, nil}

  defp to_float(value) when is_number(value), do: value * 1.0

  defp to_float(value) when is_binary(value) do
    case Float.parse(value) do
      {float, _} -> float
      :error -> 0.0
    end
  end

  defp to_float(_value), do: 0.0
end

defmodule TalesForge.Turn.Rules.SkillSplit do
  @moduledoc """
  Skill split (`SKILL_SPLIT=on`, default off; rules text in
  `priv/rules/core_mechanics.md`, "Skill split").

  A player splits one skill action into two or three parts in one turn. The
  server rolls each part at its part level (`TalesForge.Turn.Rules.Mechanics.split_levels/2`
  and `TalesForge.Turn.Rules.Mechanics.perform_part/3`). The GM narrates each part
  and invents no parts.

  All functions here are pure. The injected rolls come from the turn options
  (`:rolls`), so a test sets each part roll.

  A split action banks one learning chance at most. The first part that
  earns a learning chance banks it, and the other parts bank nothing.
  """

  alias TalesForge.Turn.Rules.Mechanics
  alias TalesForge.Turn.Structs.MechanicalResolution
  alias TalesForge.Turn.Structs.PlayerAction

  defmodule Check do
    @moduledoc """
    The skill check of a turn: the played action, the handler of the rules
    step, the player's text and the injected d100 `rolls` (one for each part,
    for tests).
    """
    alias TalesForge.Turn.Structs.HandlerResult
    alias TalesForge.Turn.Structs.PlayerAction

    defstruct [:player_action, :handler, :text, rolls: []]

    @typedoc "The skill check of a turn."
    @type t :: %__MODULE__{
            player_action: PlayerAction.t(),
            handler: HandlerResult.t(),
            text: String.t() | nil,
            rolls: [integer()]
          }
  end

  @split_on ~r/<!-- skill_split:on -->\n(.*?)<!-- \/skill_split:on -->\n/s
  @split_off ~r/<!-- skill_split:off -->\n(.*?)<!-- \/skill_split:off -->\n/s

  @two_words ~r/\b(twice|two (?:attacks|strikes|blows|cuts|swings|shots|attempts|tries|times)|double (?:attack|strike)|split (?:it |my \w+ )?(?:in|into) (?:two|2))\b/i
  @three_words ~r/\b(thrice|three (?:attacks|strikes|blows|cuts|swings|shots|attempts|tries|times)|triple (?:attack|strike)|split (?:it |my \w+ )?(?:in|into) (?:three|3))\b/i
  @uneven ~r/\b(\d{1,3})\s*(?:and|\/|\+|,)\s*(\d{1,3})\b/

  @doc """
  The rules text for the flag. Flag on: the text keeps the `skill_split:on`
  blocks and drops the `skill_split:off` blocks. Flag off: the reverse. The
  block markers never reach the prompt, so the text with the flag off is
  byte-identical to the text before the split rules.

      iex> text = "a\\n<!-- skill_split:on -->\\nnew\\n<!-- /skill_split:on -->\\n<!-- skill_split:off -->\\nold\\n<!-- /skill_split:off -->\\nb"
      iex> TalesForge.Turn.Rules.SkillSplit.rules_text(text, false)
      "a\\nold\\nb"
      iex> TalesForge.Turn.Rules.SkillSplit.rules_text(text, true)
      "a\\nnew\\nb"
  """
  @spec rules_text(String.t() | nil, boolean()) :: String.t() | nil
  def rules_text(nil, _on), do: nil

  def rules_text(text, true),
    do: text |> String.replace(@split_off, "") |> String.replace(@split_on, "\\1")

  def rules_text(text, false),
    do: text |> String.replace(@split_on, "") |> String.replace(@split_off, "\\1")

  @doc """
  The split count that the player text asks for (the Elixir backup of the
  Jev `split` field): 2 for "twice" or "two attacks", 3 for "three attacks",
  else 1.

      iex> TalesForge.Turn.Rules.SkillSplit.count_from_text("I attack him twice")
      2
      iex> TalesForge.Turn.Rules.SkillSplit.count_from_text("I make two attacks with my sword")
      2
      iex> TalesForge.Turn.Rules.SkillSplit.count_from_text("three strikes, fast")
      3
      iex> TalesForge.Turn.Rules.SkillSplit.count_from_text("I attack")
      1
  """
  @spec count_from_text(String.t() | nil) :: 1..3
  def count_from_text(text) when is_binary(text) do
    cond do
      Regex.match?(@three_words, text) -> 3
      Regex.match?(@two_words, text) -> 2
      true -> 1
    end
  end

  def count_from_text(_text), do: 1

  @doc """
  The two uneven parts in the player text, for example "at 95 and 55", or nil.

      iex> TalesForge.Turn.Rules.SkillSplit.uneven_from_text("a strong cut at 95 and a quick jab at 55")
      [95, 55]
      iex> TalesForge.Turn.Rules.SkillSplit.uneven_from_text("two attacks, 95 and 55")
      [95, 55]
      iex> TalesForge.Turn.Rules.SkillSplit.uneven_from_text("I attack")
      nil
  """
  @spec uneven_from_text(String.t() | nil) :: [pos_integer()] | nil
  def uneven_from_text(text) when is_binary(text) do
    case Regex.run(@uneven, text) do
      [_, a, b] -> [String.to_integer(a), String.to_integer(b)]
      nil -> uneven_at_pairs(text)
    end
  end

  def uneven_from_text(_text), do: nil

  # "a strong cut at 95 and a quick jab at 55": two "at <n>" numbers.
  defp uneven_at_pairs(text) do
    case Regex.scan(~r/\bat (\d{1,3})\b/i, text) do
      [[_, a], [_, b]] -> [String.to_integer(a), String.to_integer(b)]
      _other -> nil
    end
  end

  @doc """
  The split request of the action: the uneven parts in the text, else the
  `"split"` parameter (Jev or the heuristic), else the count in the text.
  Returns 1 when the player asks for no split.

      iex> alias TalesForge.Turn.Structs.{PlayerAction, SingleAction}
      iex> action = %PlayerAction{action: %SingleAction{action_type: :combat, parameters: %{"split" => 2}}}
      iex> TalesForge.Turn.Rules.SkillSplit.request(action, "I strike")
      2
      iex> TalesForge.Turn.Rules.SkillSplit.request(action, "two cuts at 95 and 55")
      [95, 55]
  """
  @spec request(PlayerAction.t(), String.t() | nil) :: 1..3 | [pos_integer()]
  def request(%PlayerAction{action: action}, text) do
    param = split_param(action && action.parameters)
    count = if param > 1, do: param, else: count_from_text(text)

    parts = uneven_from_text(text)

    cond do
      is_list(parts) and count == 2 -> parts
      is_list(parts) and count == 1 and split_word?(text) -> parts
      true -> count
    end
  end

  defp split_word?(text) when is_binary(text), do: Regex.match?(~r/\bsplit\b/i, text)
  defp split_word?(_text), do: false

  defp split_param(%{"split" => n}) when n in [2, 3], do: n
  defp split_param(_params), do: 1

  @doc """
  The server check of a turn with the split. A turn with no split request
  plays as `Mechanics.apply_server_mechanics/3`. A refused split plays one
  normal attempt, and the resolution carries the refusal for the story.

  The check's `rolls` are injected d100 rolls (one for each part).
  """
  @spec apply(map(), Check.t()) :: {map(), MechanicalResolution.t()}
  def apply(character, %Check{player_action: player_action, handler: handler} = check) do
    skill = check_skill(player_action, handler)

    case {skill, request(player_action, check.text)} do
      {nil, _request} ->
        Mechanics.apply_server_mechanics(character, player_action, handler)

      {_skill, 1} ->
        character |> once(skill, check) |> with_split(nil)

      skill_request ->
        split_or_refuse(character, skill_request, check)
    end
  end

  defp split_or_refuse(character, {skill, request}, %Check{handler: handler} = check) do
    level = {Mechanics.raw_level(character, skill), effective(character, skill, handler)}

    case Mechanics.split_levels(level, request) do
      {:ok, parts} ->
        split(character, {skill, parts}, check.rolls)

      {:error, reason} ->
        character
        |> once(skill, check)
        |> with_split(%{"requested" => requested(request), "refused" => Atom.to_string(reason)})
    end
  end

  # One normal attempt with the first injected roll.
  defp once(character, skill, %Check{} = check),
    do:
      Mechanics.perform_and_apply(character, skill,
        roll: List.first(check.rolls),
        modifier: modifier(check.handler)
      )

  defp check_skill(player_action, handler) do
    action_skill =
      player_action.action.parameters
      |> Map.get("skill")
      |> Mechanics.normalize_skill_name()

    Mechanics.resolve_check_skill(handler.handler, handler.skill, action_skill)
  end

  defp modifier(handler), do: (handler.state_hints || %{})["roll_modifier"] || 0

  defp effective(character, skill, handler),
    do: max(0, Mechanics.effective_level(character, skill) + modifier(handler))

  defp requested(parts) when is_list(parts), do: parts
  defp requested(count), do: count

  # One normal attempt; `split` is nil or the refused request.
  defp with_split({updated, resolution}, split), do: {updated, %{resolution | split: split}}

  # Each part rolls against the character before the turn. The first part
  # that earns a learning chance gives the character after the turn; the
  # other parts bank nothing (one learning chance for each split action).
  defp split(character, {skill, parts}, rolls) do
    results = perform_parts(character, {skill, parts}, rolls)

    {updated, lp} =
      Enum.find_value(results, {character, 0.0}, fn {char, res} ->
        if (res.lp_awarded || 0) > 0, do: {char, res.lp_awarded}
      end)

    {_char, best} = Enum.max_by(results, fn {_char, res} -> rank(res.outcome) end, fn -> nil end)
    rows = Enum.map(results, &part_row/1)

    {updated,
     %{
       best
       | lp_awarded: lp,
         parts: rows,
         split: %{"requested" => length(parts), "parts" => parts},
         notes: split_notes(rows)
     }}
  end

  # One attempt per part, each with its injected roll (nil: a random roll).
  defp perform_parts(character, {skill, parts}, rolls) do
    for {level, i} <- Enum.with_index(parts),
        do: Mechanics.perform_part(character, {skill, level}, Enum.at(rolls, i))
  end

  defp part_row({_char, res}),
    do: %{"level" => res.effective_skill, "roll" => res.roll, "outcome" => res.outcome}

  defp split_notes(part_rows) do
    "Split into #{length(part_rows)} parts: " <>
      Enum.map_join(part_rows, ", ", &"#{&1["level"]} rolled #{&1["roll"]} (#{&1["outcome"]})") <>
      ". One learning chance at most."
  end

  defp rank("critical_success"), do: 3
  defp rank("success"), do: 2
  defp rank("partial_success"), do: 1
  defp rank(_outcome), do: 0

  @doc """
  The GM prompt section for a split, or nil when the turn has no split.

      iex> alias TalesForge.Turn.Structs.MechanicalResolution, as: M
      iex> TalesForge.Turn.Rules.SkillSplit.prompt_section(%M{})
      nil
  """
  @spec prompt_section(MechanicalResolution.t() | term()) :: String.t() | nil
  def prompt_section(%MechanicalResolution{parts: parts, skill: skill}) when is_list(parts) do
    lines =
      parts
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {part, i} ->
        "- Part #{i}: level #{part["level"]}, roll #{part["roll"]}, result #{part["outcome"]}"
      end)

    """
    ## Skill split (rolled by the server)
    The player split one #{skill} action into #{length(parts)} parts. Narrate each part and its result in this order. Narrate only these parts, with these results.
    #{lines}
    """
  end

  def prompt_section(%MechanicalResolution{split: %{"refused" => reason} = split, skill: skill}) do
    """
    ## Skill split (refused by the server)
    The player asked to split one #{skill} action (#{inspect(split["requested"])}). The server refused the split: #{reason_text(reason)} The server rolled one normal attempt. In the story, show that this split needs more skill. Then narrate the one attempt.
    """
  end

  def prompt_section(_mechanical), do: nil

  defp reason_text("below_start"),
    do: "the raw skill level is below the split start (#{settings().start})."

  defp reason_text("below_triple"),
    do: "three parts or uneven parts need a raw skill level of #{settings().triple} or more."

  defp reason_text("part_below_minimum"),
    do: "each uneven part must be #{settings().min_uneven_part} or more."

  defp reason_text("parts_do_not_sum"), do: "the parts must sum to the skill level."
  defp reason_text(_reason), do: "the request is not a valid split."

  defp settings, do: TalesForge.Config.skill_split_settings()
end

defmodule TalesForge.Turn.Rules.Reflection do
  @moduledoc """
  Which skills a player's words reflect on, practise or study (decision
  2026-10-09, skill growth from level 10, `docs/decisions.md`).

  From `reflection_level` (10) a skill only grows on a long rest if the
  character reflected on it, practised or studied it, or trained it since the
  last long rest (`TalesForge.Turn.Rules.Progression.resolve_rest/3`). This module is
  the simple Elixir rule for the words: a reflection verb ("reflect on",
  "practise", "study", "go over", "think back on", "meditate on", "drill",
  "rehearse", "spar") plus a word that names the skill ("sword", "haggling",
  "lockpicking"). Both must be in the text; a skill name alone, or a verb with
  no skill, counts for nothing.

  `TalesForge.Turn.Processor` keeps the skills found, plus a skill trained
  with a trainer, in the character's `"reflecting"` list until the next long
  rest, so reflecting the turn before sleeping counts as well.
  """

  @verbs ~r/\b(reflect\w*|practi[cs]\w*|stud(?:y|ies|ying|ied)|go(?:es|ing)? over|went over|think(?:s|ing)? (?:back )?(?:on|over|about)|thought (?:back )?(?:on|over|about)|meditat\w*|drill\w*|rehears\w*|spar(?:s|ring)?|mull\w* over|ponder\w*)\b/i

  # Words that name each skill in play. Literal skill names, as in
  # TalesForge.Turn.Rules.Mechanics.skill_stat_map/0.
  @skill_words [
    {"melee_combat",
     ~r/\b(melee|sword\w*|blade\w*|axe|mace|spear\w*|swordplay|fencing|fight\w*|footwork)\b/i},
    {"ranged_combat", ~r/\b(ranged|bow\w*|archery|arrow\w*|shoot\w*|aim|throwing)\b/i},
    {"unarmed_combat", ~r/\b(unarmed|fists?|brawl\w*|wrestl\w*|grappl\w*|punch\w*)\b/i},
    {"tactics", ~r/\b(tactic\w*|strateg\w*)\b/i},
    {"dodge", ~r/\b(dodg\w*|evasion|evading)\b/i},
    {"stealth", ~r/\b(stealth|sneak\w*|hiding)\b/i},
    {"lockpicking", ~r/\b(lock\s?pick\w*|locks)\b/i},
    {"climbing", ~r/\b(climb\w*)\b/i},
    {"persuasion", ~r/\b(persua\w*|haggl\w*|bargain\w*|negotiat\w*)\b/i},
    {"deception", ~r/\b(decepti\w*|deceiv\w*|lies|lying|bluff\w*)\b/i},
    {"intimidation", ~r/\b(intimidat\w*|threat\w*)\b/i},
    {"insight", ~r/\b(insight|reading people)\b/i},
    {"etiquette", ~r/\b(etiquette|manners)\b/i},
    {"survival", ~r/\b(survival|woodcraft)\b/i},
    {"tracking", ~r/\b(track\w*)\b/i},
    {"history", ~r/\b(history|lore)\b/i},
    {"arcana", ~r/\b(arcan\w*|magic|spells?)\b/i}
  ]

  @doc """
  The skills the text reflects on, practises or studies, sorted; `[]` when it
  has no reflection verb or names no skill.

      iex> TalesForge.Turn.Rules.Reflection.skills("Before I sleep I go over the day's swordplay in my head")
      ["melee_combat"]
      iex> TalesForge.Turn.Rules.Reflection.skills("I practise my haggling and think back on the lies Rusk told")
      ["deception", "persuasion"]
      iex> TalesForge.Turn.Rules.Reflection.skills("I go to sleep")
      []
      iex> TalesForge.Turn.Rules.Reflection.skills("I sharpen my sword")
      []
  """
  @spec skills(String.t() | nil) :: [String.t()]
  def skills(text) when is_binary(text) do
    if Regex.match?(@verbs, text) do
      @skill_words
      |> Enum.filter(fn {_skill, pattern} -> Regex.match?(pattern, text) end)
      |> Enum.map(fn {skill, _} -> skill end)
      |> Enum.sort()
    else
      []
    end
  end

  def skills(_text), do: []

  @doc "The skills `skill_words` covers (for the parity test with `TalesForge.Turn.Rules.Mechanics`)."
  @spec covered_skills() :: [String.t()]
  def covered_skills, do: @skill_words |> Enum.map(&elem(&1, 0)) |> Enum.sort()
end

defmodule TalesForge.Turn.Rules.Train do
  @moduledoc """
  Training with an NPC trainer (the `train` handler).

  A session qualifies when the skill is named, the trainer is present, has an
  authored level in the skill at least 5 above the character's, charges a fee
  the character can pay (per day, one-day minimum) and the character is not
  down or dead.

  The session is **one free improvement attempt** (no LP spent) with **+5**
  on the d100 (`TalesForge.Turn.Rules.Progression.train/3`, decision 2026-10-07).
  No LP or failures are needed.
  """

  alias TalesForge.Coerce
  alias TalesForge.Turn.Rules.Mechanics
  alias TalesForge.Turn.Rules.Progression
  alias TalesForge.Turn.Trade.Inventory
  alias TalesForge.World.Clock

  defmodule Session do
    @moduledoc """
    Who takes part in a training session: the character, the trainer's
    definition (`nil` when unknown) and the ids of the NPCs present.
    """
    defstruct [:character, :trainer, present_ids: []]

    @typedoc "The character, the trainer and who is present."
    @type t :: %__MODULE__{
            character: map(),
            trainer: map() | nil,
            present_ids: [String.t()] | nil
          }
  end

  @doc """
  Runs a training action. Returns the character, the attempts (tagged with
  `trainer_npc_id`), `"took_place"` or `"declined"`, and the ticks that pass
  (one when declined). Option: `:improvement_rolls` (injected d100s for
  tests).
  """
  @spec apply(Session.t(), struct(), keyword()) ::
          {map(), [map()], String.t(), non_neg_integer()}
  def apply(%Session{character: character} = session, action, opts \\ []) do
    params = action.parameters || %{}
    skill = Mechanics.normalize_skill_name(Map.get(params, "skill"))
    ticks = Clock.clamp_wait(Map.get(params, "ticks"))
    npc_id = action.target

    case qualify(session, skill, ticks) do
      {:ok, fee} ->
        rolls = opts[:improvement_rolls] || %{}
        {taught, entry} = Progression.train(character, skill, rolls)
        coins = Inventory.deduct_coins(Map.get(taught, "coins", %{}), fee)
        taught = Map.put(taught, "coins", coins)
        {taught, [Map.put(entry, "trainer_npc_id", npc_id)], "took_place", ticks}

      {:error, _} ->
        {character, [], "declined", 1}
    end
  end

  @doc """
  Whether a training session may take place: `{:ok, fee_copper}` or
  `{:error, reason}`.
  """
  @spec qualify(Session.t(), String.t() | nil, integer()) ::
          {:ok, pos_integer()} | {:error, atom()}
  def qualify(%Session{} = session, skill, ticks),
    do: session |> facts(skill) |> verdict(ticks)

  defp facts(%Session{character: character, trainer: npc_def, present_ids: present_ids}, skill) do
    %{
      skill: skill,
      npc_id: Map.get(npc_def || %{}, "id"),
      present_ids: List.wrap(present_ids),
      npc_skill: get_in(npc_def || %{}, ["skills", skill]),
      fee_rate: Map.get(npc_def || %{}, "fee_copper"),
      raw: character |> get_in(["skills", skill]) |> Coerce.to_int(0),
      vitality: training_vitality(character),
      coins: Map.get(character, "coins", %{})
    }
  end

  defp verdict(%{skill: skill, npc_id: npc_id, npc_skill: npc_skill} = f, ticks) do
    cond do
      not is_binary(skill) or skill == "" ->
        {:error, :no_skill}

      not is_binary(npc_id) or npc_id == "" ->
        {:error, :no_npc}

      npc_id not in f.present_ids ->
        {:error, :not_present}

      not is_integer(npc_skill) ->
        {:error, :no_skill_rating}

      npc_skill < f.raw + Progression.trainer_bonus() ->
        {:error, :gap}

      true ->
        paid_verdict(f, ticks)
    end
  end

  defp paid_verdict(%{fee_rate: fee_rate} = f, ticks) do
    cond do
      not (is_integer(fee_rate) and fee_rate > 0) ->
        {:error, :no_fee}

      Inventory.coin_total_copper(f.coins) < session_fee(fee_rate, ticks) ->
        {:error, :cannot_pay}

      f.vitality not in ["ok", "hurt"] ->
        {:error, :vitality}

      true ->
        {:ok, session_fee(fee_rate, ticks)}
    end
  end

  @doc """
  The fee for a session of `ticks`: the daily rate per started day, at least
  one day.

      iex> TalesForge.Turn.Rules.Train.session_fee(50, 288)
      150
  """
  @spec session_fee(pos_integer(), integer()) :: pos_integer()
  def session_fee(fee_copper, ticks) when is_integer(fee_copper) and fee_copper > 0 do
    days = max(1, ceil(ticks / Clock.ticks_per_day()))
    fee_copper * days
  end

  # Stamped down/dead without wounding — Mechanics.vitality/1 derives down from wounds.
  defp training_vitality(character) do
    case Map.get(character, "vitality") do
      vitality when vitality in ["down", "dead"] -> vitality
      _ -> Mechanics.vitality(character)
    end
  end
end
