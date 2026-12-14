defmodule TalesForge.Game.Notice.Detail do
  @moduledoc """
  How much the character notices (decision 2026-10-12, "high vs low skills
  storytelling"; `SKILL_DETAIL_LEVEL=on`). All functions are pure.

    * `level/1` — the detail level from the server's resolution;
    * `passive_level/1` — the level on a turn with no roll;
    * `details/3` — 0 to 2 true details from the world state.

  The thresholds are in `priv/rules/detail_levels.json`. The server selects
  the details; the GM only narrates them.
  """

  alias TalesForge.Game.Actions.MechanicalResolution

  @path Path.expand("../../../priv/rules/detail_levels.json", __DIR__)
  @external_resource @path
  @rules @path |> File.read!() |> Jason.decode!()
  @order [:low, :medium, :high]

  @type level :: :low | :medium | :high

  @trait_words %{
    {"neuroticism", :high} => "is on edge",
    {"neuroticism", :low} => "stays calm under pressure",
    {"agreeableness", :high} => "is eager to please",
    {"agreeableness", :low} => "is guarded and hard to win over",
    {"extraversion", :high} => "loves to talk",
    {"extraversion", :low} => "keeps to themselves",
    {"conscientiousness", :high} => "is careful and exact",
    {"conscientiousness", :low} => "is careless with details",
    {"openness", :high} => "is open to new ideas",
    {"openness", :low} => "is set in their ways"
  }

  @doc """
  The detail level of a rolled action. The effective skill sets the base
  level. A success with a margin of 25 or more, or a critical success, adds one level.
  A failure keeps the base level. With no roll: the effective skill one level
  lower (see `passive_level/1`), or `:low` when there is no skill.

      iex> alias TalesForge.Game.Actions.MechanicalResolution, as: M
      iex> TalesForge.Game.Notice.Detail.level(%M{skill: "insight", roll: 20, effective_skill: 15, outcome: "failure"})
      :low
      iex> TalesForge.Game.Notice.Detail.level(%M{skill: "insight", roll: 45, effective_skill: 40, outcome: "partial_success"})
      :medium
      iex> TalesForge.Game.Notice.Detail.level(%M{skill: "insight", roll: 10, effective_skill: 40, outcome: "success"})
      :high
      iex> TalesForge.Game.Notice.Detail.level(%M{skill: "insight", roll: 2, effective_skill: 20, outcome: "critical_success"})
      :medium
      iex> TalesForge.Game.Notice.Detail.level(%M{skill: "insight", roll: 90, effective_skill: 70, outcome: "failure"})
      :high
      iex> TalesForge.Game.Notice.Detail.level(%M{skill: nil, roll: nil, effective_skill: nil})
      :low
  """
  @spec level(MechanicalResolution.t() | map()) :: level()
  def level(%{roll: roll, effective_skill: skill} = mechanical)
      when is_integer(roll) and is_number(skill) do
    base = base_level(skill)
    if bonus?(mechanical), do: up(base), else: base
  end

  def level(%{effective_skill: skill}) when is_number(skill), do: down(base_level(skill))
  def level(_mechanical), do: :low

  @doc """
  The level on a turn with no roll: the character's perception skill (or
  insight, the same sense today) sets the base level, one level lower.

      iex> TalesForge.Game.Notice.Detail.passive_level(%{"character" => %{"skills" => %{"insight" => 65}}})
      :medium
      iex> TalesForge.Game.Notice.Detail.passive_level(%{})
      :low
  """
  @spec passive_level(map()) :: level()
  def passive_level(world) do
    skills = get_in(world, ["character", "skills"]) || %{}

    @rules["passive_skills"]
    |> Enum.find_value(0, &number(skills[&1]))
    |> base_level()
    |> down()
  end

  @doc """
  The details the character notices at `level`, true in `world`: 0 at low,
  1 at medium, 2 at high. The sources, in order:

    1. a front fact with a `notice` field (`skill`, `min_level`) for this
       skill (or `"any"`), at that level or higher;
    2. for each present NPC: the mood under the surface (the NPC reaction),
       the concern on their mind, and one strong personality trait.

  `world` is the turn's world state plus `"npc_profiles"` (the present NPCs:
  `name`, `personality_traits`, `concern_focus` and `reaction`, the NPC's
  gut reaction) and `"front_facts"`. Each
  detail is hidden from the player today; none is made up.

      iex> world = %{
      ...>   "present_npcs" => ["innkeep"],
      ...>   "npc_profiles" => [%{"id" => "innkeep", "name" => "Brenna Holt",
      ...>     "concern_focus" => "the restless hills", "reaction" => %{"emotion" => "wary"},
      ...>     "personality_traits" => %{"neuroticism" => 3, "extraversion" => 8}}]
      ...> }
      iex> TalesForge.Game.Notice.Detail.details(world, "insight", :low)
      []
      iex> TalesForge.Game.Notice.Detail.details(world, "insight", :medium)
      ["Under the surface, Brenna Holt is wary."]
      iex> TalesForge.Game.Notice.Detail.details(world, "insight", :high)
      ["Under the surface, Brenna Holt is wary.", "Brenna Holt's mind is on the restless hills."]
  """
  @spec details(map(), String.t() | nil, level()) :: [String.t()]
  def details(world, skill, level) do
    count = @rules["details"][Atom.to_string(level)] || 0

    (front_details(world, skill, level) ++ npc_details(world))
    |> Enum.uniq()
    |> Enum.take(count)
  end

  @doc "The number of details at `level`."
  @spec count(level()) :: non_neg_integer()
  def count(level), do: @rules["details"][Atom.to_string(level)] || 0

  defp front_details(world, skill, level) do
    world
    |> Map.get("front_facts", [])
    |> Enum.filter(fn fact ->
      notice = fact["notice"] || %{}

      is_binary(fact["text"]) and notice["skill"] in [skill, "any"] and
        rank(level) >= rank(to_level(notice["min_level"]))
    end)
    |> Enum.map(& &1["text"])
  end

  defp npc_details(world) do
    present = List.wrap(world["present_npcs"])

    world
    |> Map.get("npc_profiles", [])
    |> Enum.filter(&(&1["id"] in present))
    |> Enum.flat_map(fn npc ->
      name = npc["name"] || npc["id"]

      [
        mood_detail(name, npc["reaction"]),
        concern_detail(name, npc["concern_focus"]),
        trait_detail(name, npc["personality_traits"])
      ]
      |> Enum.reject(&is_nil/1)
    end)
  end

  defp mood_detail(name, %{"emotion" => emotion}) when is_binary(emotion) and emotion != "",
    do: "Under the surface, #{name} is #{emotion}."

  defp mood_detail(_name, _mood), do: nil

  defp concern_detail(name, focus) when is_binary(focus) and focus != "",
    do: "#{name}'s mind is on #{focus}."

  defp concern_detail(_name, _focus), do: nil

  defp trait_detail(name, traits) when is_map(traits) do
    traits
    |> Enum.flat_map(fn {trait, value} -> trait_end(trait, number(value)) end)
    |> Enum.sort()
    |> case do
      [{_strength, words} | _] -> "#{name} #{words}."
      [] -> nil
    end
  end

  defp trait_detail(_name, _traits), do: nil

  # A strong trait (8+ or 2-), strongest first.
  defp trait_end(trait, value) when is_number(value) and value >= 8,
    do: words(trait, :high, -value)

  defp trait_end(trait, value) when is_number(value) and value <= 2,
    do: words(trait, :low, value - 10)

  defp trait_end(_trait, _value), do: []

  defp words(trait, side, strength) do
    case Map.get(@trait_words, {trait, side}) do
      nil -> []
      words -> [{strength, words}]
    end
  end

  defp bonus?(%{outcome: "critical_success"}), do: true

  defp bonus?(%{roll: roll, effective_skill: skill, outcome: "success"}),
    do: skill - roll >= @rules["success_margin"]

  defp bonus?(_mechanical), do: false

  defp base_level(skill) do
    Enum.find_value(@rules["levels"], :low, fn band ->
      if skill >= band["min"] and skill <= Map.get(band, "max", skill),
        do: String.to_existing_atom(band["level"])
    end)
  end

  defp up(level), do: Enum.at(@order, min(rank(level) + 1, 2))
  defp down(level), do: Enum.at(@order, max(rank(level) - 1, 0))
  defp rank(level), do: Enum.find_index(@order, &(&1 == level)) || 0

  defp to_level(level) when level in @order, do: level
  defp to_level(level) when level in ~w(low medium high), do: String.to_existing_atom(level)
  defp to_level(_level), do: :high

  defp number(n) when is_number(n), do: n
  defp number(_n), do: nil
end

defmodule TalesForge.Game.Notice do
  @moduledoc """
  The stage after the mechanics and the NPC reactions, before the prompt
  (`SKILL_DETAIL_LEVEL=on`): the skill sets how much the character notices
  (`TalesForge.Game.Notice.Detail`). Writes `notice` (`level` and `details`) and adds
  it to the outcome record, so the turn log shows it. With the flag off the
  stage passes the turn through. Each NPC profile gets the NPC's gut
  reaction from the turn's cast (`TalesForge.Characters.Cast.reactions/1`).
  """

  alias TalesForge.Characters.Cast
  alias TalesForge.Game.Notice.Detail
  alias TalesForge.Game.Turn.State

  @doc "Writes `notice`."
  @spec select(State.t()) :: State.t()
  def select(%State{} = turn) do
    if State.flag?(turn, :skill_detail_level), do: notice(turn), else: turn
  end

  defp notice(%State{outcome: %{board: board, mechanical: mechanical} = outcome} = turn) do
    world = board.world
    level = level(mechanical, world)
    present = List.wrap(world["present_npcs"])

    view =
      world
      |> Map.put("npc_profiles", turn |> profiles(present, level) |> with_reactions(board.cast))
      |> Map.put("front_facts", front_facts(board))

    notice = %{level: level, details: Detail.details(view, mechanical.skill, level)}
    board = put_record(board, notice)
    %{turn | notice: notice, outcome: %{outcome | board: board}}
  end

  defp level(%{roll: roll} = mechanical, _world) when is_integer(roll),
    do: Detail.level(mechanical)

  defp level(_mechanical, world), do: Detail.passive_level(world)

  # No profile lookup when the level gives no detail.
  defp profiles(_turn, [], _level), do: []

  defp profiles(turn, present, level) do
    if Detail.count(level) > 0, do: turn.adapters.profiles.(turn.session.id, present), else: []
  end

  defp with_reactions(profiles, cast) do
    reactions = Cast.reactions(cast)
    Enum.map(profiles, &Map.put(&1, "reaction", reactions[&1["id"]]))
  end

  defp front_facts(board) do
    board
    |> Map.get(:sim, %{})
    |> Map.get(:fronts, [])
    |> Enum.flat_map(fn front ->
      definition = Map.get(front, :definition) || %{}
      List.wrap(definition["notice_facts"])
    end)
  end

  defp put_record(%{outcome: %{} = record} = board, notice),
    do: %{
      board
      | outcome:
          Map.put(record, "notice", %{
            "level" => Atom.to_string(notice.level),
            "details" => notice.details
          })
    }

  defp put_record(board, _notice), do: board
end
