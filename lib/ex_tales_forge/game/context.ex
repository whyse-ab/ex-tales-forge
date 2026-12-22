defmodule TalesForge.Game.Context do
  @moduledoc """
  Builds what the intent step and the GM see of a game session.

  - `build_intent_context/2`: the facts the intent step validates the
    player's action against (location, exits, present NPCs, their stock,
    the character, valid skills).
  - `build_gm_context/2`: the GM/scene context (rules, intent context, world
    state, the session's cast, opening scene, and the gestures of recent
    turns, `TalesForge.Game.Checks.Gestures`). The turn adds its own data
    before `TalesForge.AI.Prompt.Assemble` turns it into messages.

  The people come from the session's cast (`TalesForge.Characters.Cast`): pass
  the turn's cast, or the functions load it (`TalesForge.Characters.cast/1`).
  """

  # NON-NEGOTIABLE: Core runtime. Pure Ecto + game logic only.
  # Rules come from AI.Prompt.Files (which may be pack-aware), but state is Ecto.

  alias TalesForge.Characters
  alias TalesForge.Characters.Cast
  alias TalesForge.Game.Actions.MechanicalResolution
  alias TalesForge.Game.Checks.Gestures
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Memories, as: EarnedMemories
  alias TalesForge.Game.Chronicle.Start.Memories
  alias TalesForge.Game.Rules.Mechanics
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo
  alias TalesForge.World.Crossroads
  alias TalesForge.World.Perception
  alias TalesForge.World.Schemas.Scene

  @doc ~s(The session's adventure id; `"crossroads_ledger"` when the world state has none.)
  @spec adventure_id(map() | nil) :: String.t()
  def adventure_id(world) when is_map(world) do
    Map.get(world, "adventure_id") || "crossroads_ledger"
  end

  def adventure_id(_), do: "crossroads_ledger"

  @doc """
  The intent context: a string-keyed map of what the player can act on right
  now. `cast` is the session's cast; nil loads it.
  """
  @spec build_intent_context(GameSession.t(), Cast.t() | nil) :: map()
  def build_intent_context(%GameSession{} = session, cast \\ nil) do
    cast = cast || Characters.cast(session.id)
    world = session.world_state || %{}
    location_id = Map.get(world, "location_id", "weary_pilgrim")
    location = Crossroads.runtime_location(world, location_id)
    character = Map.get(world, "character", %{})
    exits = exits(world, location_id, location)

    world
    |> location_fields(location_id, location)
    |> Map.merge(people_fields(session.id, present_npcs_for(world, cast), cast))
    |> Map.merge(%{
      "session_id" => session.id,
      "exits" => exits,
      "exit_names" => exit_names(world, exits),
      "character" => character_summary(character),
      "player_inventory" => Map.get(character, "inventory", []),
      "situation_lines" => Map.get(world, "situation_lines", []),
      "valid_skills" => valid_skills(),
      # For movement (not printed in the prompt): every place.
      "places" => Map.get(world, "locations") || Crossroads.locations()
    })
    |> put_features(world)
    |> TalesForge.World.put_spots(world)
  end

  defp valid_skills, do: Mechanics.skill_stat_map() |> Map.keys() |> Enum.sort()

  # The people: who is here, what they sell and their details, and (for
  # movement, not printed in the prompt) where the people who are not here
  # are (TalesForge.Game.Rules.Movement).
  defp people_fields(session_id, present_npcs, cast) do
    %{
      "present_npcs" => present_npcs,
      "npc_stock" => npc_stock(session_id, present_npcs),
      "npc_details" => npc_details(present_npcs, cast),
      "npc_locations" => npc_locations(cast, present_npcs)
    }
  end

  # Where the player is: the place's id, name, blurb, fixtures and ground items.
  defp location_fields(world, location_id, location) do
    %{
      "location_id" => location_id,
      "location_name" => Map.get(world, "location_name", Map.get(location, "name", location_id)),
      "location_blurb" => Map.get(location, "blurb", ""),
      "fixtures" => Map.get(location, "fixtures", []),
      "ground_items" => Map.get(location, "ground_items", [])
    }
  end

  # The exits include the parent and the children
  # (TalesForge.Game.Rules.Movement.exits/2).
  defp exits(world, location_id, _location),
    do: TalesForge.Game.Rules.Movement.exits(world, location_id)

  # What each present NPC has in stock, from the chronicle (#920).
  defp npc_stock(session_id, present_npcs), do: Chronicle.Cast.stock(session_id, present_npcs)

  # Session features that change movement (hierarchical locations), only
  # when the session has any, so other contexts stay as before.
  defp put_features(context, %{"features" => [_ | _] = features}),
    do: Map.put(context, "features", features)

  defp put_features(context, _world), do: context

  # Where the living people who are not here are.
  defp npc_locations(cast, present_npcs) do
    cast
    |> Cast.sorted()
    |> Enum.reject(&(&1.slug in present_npcs or &1.vitality == "dead"))
    |> Enum.filter(&is_binary(&1.location_id))
    |> Map.new(&{&1.slug, %{"name" => &1.name || &1.slug, "location_id" => &1.location_id}})
  end

  @doc """
  The intent context as prompt text (fixtures, ground items, situation,
  character, exits, skills). The place and the people are in
  `scene_now_section/1`. The coins and the pack are in `TalesForge.Game.Checks.StateFacts`.
  """
  @spec format_intent_context(map()) :: String.t()
  def format_intent_context(context) do
    (place_lines(context) ++
       [
         "Situation:",
         Enum.join(context["situation_lines"] || ["(none)"], "\n"),
         "Character:",
         Jason.encode!(Map.delete(context["character"] || %{}, "location_id"), pretty: true),
         "Available exits:",
         listed(context["exits"], &exit_line(context, &1)),
         "Valid skills: #{Enum.join(context["valid_skills"], ", ")}"
       ])
    |> Enum.join("\n")
  end

  # The place is in "Scene now"; the blurb only when the opening did not tell it.
  defp place_lines(context) do
    features(context["location_blurb"]) ++
      [
        "Fixtures:",
        Enum.join(context["fixtures"] || [], ", "),
        "Ground items:",
        Jason.encode!(context["ground_items"] || [], pretty: true)
      ]
  end

  defp features(blurb) when blurb in [nil, ""], do: []
  defp features(blurb), do: ["Location features:", blurb]

  # One line per item, then "- none".
  defp listed(items, line), do: Enum.join(Enum.map(items, line) ++ ["- none"], "\n")

  defp exit_line(context, exit_id),
    do: "- #{exit_id} (#{Map.get(context["exit_names"], exit_id, exit_id)})"

  @doc """
  The GM/scene context for a session (atom-keyed map). `cast` is the
  session's cast; nil loads it.
  """
  @spec build_gm_context(GameSession.t(), Cast.t() | nil) :: map()
  def build_gm_context(%GameSession{} = session, cast \\ nil) do
    cast = cast || Characters.cast(session.id)
    intent = build_intent_context(session, cast)
    world = session.world_state || %{}
    adventure_id = Map.get(world, "adventure_id")
    opening = TalesForge.World.opening_scene(session.id)

    %{
      session_id: session.id,
      rules: TalesForge.AI.Prompt.Files.load_rules(adventure_id),
      intent_context: intent,
      formatted_intent: intent |> drop_told_blurb(opening) |> format_intent_context(),
      world_state: world,
      cast: cast,
      opening_scene: opening,
      recent_gestures: recent_gestures(session),
      strangers: Chronicle.Strangers.of(session.id),
      memories: earned_memories(session)
    }
  end

  # The active earned memories of the player character, newest first (#1173).
  defp earned_memories(session) do
    int = get_in(session.world_state || %{}, ["character", "stats", "INT"])
    who = Chronicle.Cast.player(session.id)
    EarnedMemories.active(Chronicle.load(session.id), who, int).earned
  end

  # The opening already told the place's blurb: the GM gets it once.
  defp drop_told_blurb(intent, %Scene{narrative: narrative}) when is_binary(narrative) do
    blurb = intent["location_blurb"]

    if is_binary(blurb) and blurb != "" and String.contains?(narrative, blurb),
      do: Map.delete(intent, "location_blurb"),
      else: intent
  end

  defp drop_told_blurb(intent, _opening), do: intent

  @doc """
  Gestures and stock lines in the GM narration of the session's last
  `TalesForge.Game.Checks.Gestures.recent_turns/0` turns, newest first, which the
  per-turn prompt lists as spent.
  """
  @spec recent_gestures(GameSession.t()) :: [Gestures.t()]
  def recent_gestures(%GameSession{} = session) do
    import Ecto.Query

    Turn
    |> where([t], t.game_session_id == ^session.id)
    |> order_by([t], desc: t.turn_number)
    |> limit(^Gestures.recent_turns())
    |> select([t], t.narrative)
    |> Repo.all()
    |> Enum.reverse()
    |> Gestures.recent()
  end

  @doc """
  What the character's sleep made of the
  failures they banked (`context[:rest_growth]`, set by
  `TalesForge.Game.Turn`: `attempts`, the improvement rolls the rest
  resolved, and `needs_reflection`, skills at the reflection level that were
  not reflected on). Skills that improved are named so the GM can let the
  character wake surer of them; skills that need reflection get a short line
  saying so. Never any numbers. nil when there is nothing to say and when the
  turn was not a long rest.

      iex> section = TalesForge.Game.Context.rest_growth_section(%{world_state: %{}, rest_growth: %{
      ...>   attempts: [
      ...>     %{"skill" => "melee_combat", "improved" => true},
      ...>     %{"skill" => "persuasion", "improved" => false}
      ...>   ],
      ...>   needs_reflection: ["stealth"]
      ...> }})
      iex> section =~ "They wake a little surer at: melee combat."
      true
      iex> section =~ "Their stealth has outgrown simple practice; they need to reflect on it"
      true
      iex> section =~ "persuasion"
      false
      iex> TalesForge.Game.Context.rest_growth_section(%{world_state: %{}, rest_growth: %{attempts: [], needs_reflection: []}})
      nil

  A physical skill that improved right away (`now: true`, any turn):

      iex> now = TalesForge.Game.Context.rest_growth_section(%{world_state: %{}, rest_growth: %{
      ...>   attempts: [%{"skill" => "climbing", "improved" => true}], now: true}})
      iex> now =~ "They are a little surer at: climbing."
      true
      iex> now =~ "slept"
      false
  """
  @growth_hint "If it fits, show it in a line (a steadier grip, a surer word); " <>
                 "never say \"you learned\" or name levels, points or numbers.\n"

  @spec rest_growth_section(map()) :: String.t() | nil
  def rest_growth_section(context) do
    growth = Map.get(context, :rest_growth) || %{}

    improved =
      growth
      |> Map.get(:attempts, [])
      |> Enum.filter(&(&1["improved"] == true))
      |> Enum.map(&skill_words(&1["skill"]))
      |> Enum.uniq()

    pending = growth |> Map.get(:needs_reflection, []) |> Enum.map(&skill_words/1)

    if growth[:now] do
      growth_now_section(improved)
    else
      rest_lines(improved, pending)
    end
  end

  # A physical skill that improved at the end of this turn (decision
  # 2026-10-09: physical skills improve right away).
  defp growth_now_section([]), do: nil

  defp growth_now_section(improved) do
    "## Growth: what that failure taught\n" <>
      "That failure taught their body something. They are a little surer at: " <>
      Enum.join(improved, ", ") <>
      ".\n" <> @growth_hint
  end

  defp rest_lines(improved, pending) do
    lines =
      [
        improved != [] &&
          "While the character slept, past failures sank in. They wake a little surer at: " <>
            Enum.join(improved, ", ") <> ".",
        pending != [] &&
          Enum.map_join(pending, "\n", fn skill ->
            "Their #{skill} has outgrown simple practice; they need to reflect on it " <>
              "(think it over, practise or study it deliberately, or train with someone better)."
          end)
      ]
      |> Enum.filter(&is_binary/1)

    if lines == [],
      do: nil,
      else: "## Rest: what sank in\n" <> Enum.join(lines, "\n") <> "\n" <> @growth_hint
  end

  defp skill_words(skill), do: String.replace(to_string(skill), "_", " ")

  @doc """
  The note that tells the GM to decline the player's request in character
  (`context[:player_request]` is `"decline_nefarious"`, set by the Jev intent
  path when the safety read labels the message `nefarious`), the question of
  an unclear turn, words to the room that nobody answers (#1015), or nil,
  which adds nothing to the prompt.
  """
  @spec player_request_section(map()) :: String.t() | nil
  def player_request_section(%{player_request: "decline_nefarious"}) do
    """
    ## Player request: decline in character
    The player's message asked for real-world harmful information or help. Do not provide it, not even as part of the story. Have the person addressed (or the narrator) turn it down briefly, in character and in the world's own terms, and keep the scene going.
    """
  end

  def player_request_section(%{clarify: %{} = clarify}), do: clarify_section(clarify)

  # Words to the room that nobody answers fall flat (`Chronicle.Say`, #1015).
  def player_request_section(%{npc_hooks: %{ask: %{npc: nil, words: words}}}) do
    """
    ## The player speaks to the room
    The player said to the room: "#{words}" Nobody answers: the words fall flat. Tell it in one short line, in the world. Name no person as the one who answers, and ask the player no question.
    """
  end

  def player_request_section(_context), do: nil

  # The player's intent was unclear (`TalesForge.Game.Intent.Clarify`): nothing
  # happened, and the person asks, as her patience lets her.
  defp clarify_section(%{"style" => "brusque"} = clarify) do
    """
    ## Player's intent: unclear, nothing happened
    The player said: "#{clarify["words"]}" It was unclear what they meant, so nothing happened: no item and no coins changed hands, and nobody did anything for them. #{asker(clarify)} is short on time: give a brief, terse in-character prompt to be clearer (e.g. "What is it you want?"), with no list of options. Do not narrate any of the possible meanings as done.
    """
  end

  defp clarify_section(clarify) do
    """
    ## Player's intent: unclear, nothing happened
    The player said: "#{clarify["words"]}" It was unclear what they meant, so nothing happened: no item and no coins changed hands, and nobody did anything for them. #{asker(clarify)} asks a short clarifying question in character, echoing the player's own words, and offers what they might mean: #{Enum.join(List.wrap(clarify["candidates"]), "; or ")}. (For example: "A meal? You hungry? Stew or bread and cheese?" or "Yes to the ale, or the kindling?") Do not narrate any of them as done.
    """
  end

  defp asker(%{"npc" => name}) when is_binary(name), do: name
  defp asker(_clarify), do: "The person the player addressed (or the narrator)"

  @doc "The recent exchange with the NPC (`TalesForge.Game.Context.RecentTurns.section/1`)."
  @spec recent_turns_section(map()) :: String.t() | nil
  defdelegate recent_turns_section(context), to: __MODULE__.RecentTurns, as: :section

  @doc "The \"Scene now\" section of the GM prompt (`TalesForge.Game.Context.SceneNow.section/1`)."
  @spec scene_now_section(map()) :: String.t() | nil
  defdelegate scene_now_section(context), to: __MODULE__.SceneNow, as: :section

  @doc false
  @spec character_sheet(map() | nil) :: String.t() | nil
  def character_sheet(world) do
    world = world || %{}
    character = Map.get(world, "character", %{})

    """
    ## Session (fixed for this session)
    adventure: #{adventure_id(world)}
    character: #{Map.get(character, "name", "unknown")} (#{Map.get(character, "race", "unknown")})
    #{Memories.prompt(world["starting_memories"])}
    """
    |> String.trim()
    |> Kernel.<>("\n\n" <> reasoning_cue(get_in(character, ["stats", "INT"])))
  end

  @doc """
  The GM cue for how deep the player character thinks when it inspects a
  clue or an odd detail, from its INT (3 to 18, #1173). The cue asks
  questions and never solves the mystery.

      iex> TalesForge.Game.Context.reasoning_cue(10) =~ "raw physical facts"
      true
      iex> TalesForge.Game.Context.reasoning_cue(16) =~ "who benefits"
      true
  """
  @spec reasoning_cue(term()) :: String.t()
  def reasoning_cue(int) do
    "## Reasoning (INT)
" <> reasoning_band(EarnedMemories.int(int))
  end

  defp reasoning_band(int) when int <= 11,
    do:
      "When the character inspects a clue or an odd detail, give the raw physical facts only. Give no deduction."

  defp reasoning_band(int) when int <= 13,
    do:
      "When the character inspects a clue or an odd detail, add one short inner observation about what looks odd or deliberate."

  defp reasoning_band(int) when int <= 15,
    do:
      "When the character inspects a clue or an odd detail, add one short inner observation about what looks odd or deliberate, " <>
        "and one short inner \"why\" question about what the physical facts imply (for example: why were the missing parts kept freshly oiled, not destroyed?)."

  defp reasoning_band(_int),
    do:
      "When the character inspects a clue or an odd detail, add one short inner observation about what looks odd or deliberate, " <>
        "one short inner \"why\" question about what the physical facts imply, and one sharp open question about motive or who benefits. " <>
        "Never name a suspect and never solve the mystery for the player."

  @doc "The earned memories of the GM context as a per-turn prompt section, or nil with none (#1173)."
  @spec memories_section(map()) :: String.t() | nil
  def memories_section(%{memories: [_ | _] = memories}) do
    lines = Enum.map_join(memories, "
", &"- #{&1["title"]}: #{&1["text"]}")

    "## Earned memories — newest first
" <>
      "The character remembers these things from play. Keep to them and build on them.
" <> lines
  end

  def memories_section(_context), do: nil

  # Already told to the player before turn 1. Keep it on every GM turn so the
  # model doesn't re-narrate the arrival as if it just happened (humans and bots).
  @doc false
  @spec opening_section(struct() | nil) :: String.t() | nil
  def opening_section(nil), do: nil

  def opening_section(%Scene{} = scene) do
    where = if(scene.location_name, do: " (#{scene.location_name})", else: "")

    # Not "from here": after the character leaves, this scene is history.
    """
    ## Opening scene#{where} — already told to the player
    This is how the session began. Do not rewrite or re-narrate it. The
    character may have moved on since: "Scene now" in the per-turn state
    says where they are and who is with them, and it wins over this scene.

    #{scene.narrative}
    """
    |> String.trim()
  end

  @doc """
  The server's resolution of the action (skill, roll, outcome and what the GM
  may and may not narrate) as prompt text; empty without a resolution.
  """
  @spec mechanical_bounds(MechanicalResolution.t() | term()) :: String.t()
  def mechanical_bounds(%MechanicalResolution{} = mechanical) do
    skill = mechanical.skill || "none"
    roll = if is_nil(mechanical.roll), do: "none", else: mechanical.roll
    outcome = mechanical.outcome || "none"

    bounds = """

    ## Server resolution (tone bounds only)
    skill: #{skill}
    roll: #{roll}
    outcome: #{outcome}
    """

    case mechanical.training do
      training when training in ["took_place", "declined"] ->
        bounds <> "training: #{training}\n"

      _ ->
        bounds
    end
  end

  def mechanical_bounds(_), do: ""

  @doc false
  @spec perceived_facts_section(map()) :: String.t() | nil
  def perceived_facts_section(context) do
    world = context.world_state || %{}

    case Map.fetch(world, "public_facts") do
      {:ok, facts} when is_list(facts) ->
        Perception.format_facts_section(%{"public_facts" => facts})

      _ ->
        session = %GameSession{id: context.session_id, world_state: world}
        Perception.format_facts_section(Perception.visible_world(session))
    end
  end

  # QA 2026-10-15 (Gentry, session 99817343): an empty list means nobody is
  # here. Only a world with no list at all (an old session) falls back to
  # Marta. A dead person is never present: the GM must not play them.
  defp present_npcs_for(world, cast) do
    present =
      case Map.get(world, "present_npcs") do
        list when is_list(list) -> list
        _ -> if adventure_id(world) == "tin_valley", do: [], else: ["marta_kellen"]
      end

    Enum.reject(present, &Cast.dead?(cast, &1))
  end

  # QA 2026-10-15: an exit with no location entry ("kings_road") showed its
  # raw id to the GM, and the id came out in the prose. The GM gets a name.
  @doc """
  A readable name for a place id that has no location entry.

      iex> TalesForge.Game.Context.place_name("kings_road")
      "Kings Road"
  """
  @spec place_name(String.t()) :: String.t()
  def place_name(id) when is_binary(id) do
    id |> String.split("_", trim: true) |> Enum.map_join(" ", &String.capitalize/1)
  end

  defp exit_names(world, exits) do
    Enum.into(exits, %{}, fn exit_id ->
      name =
        world
        |> Crossroads.runtime_location(exit_id)
        |> Map.get("name")
        |> Kernel.||(place_name(exit_id))

      {exit_id, name}
    end)
  end

  # A session with no cast (an old session with no NPCs) falls back
  # to the default NPCs of the world.
  defp npc_details(npc_ids, cast) when cast == %{},
    do: Map.new(npc_ids, &{&1, Map.get(Crossroads.npcs(), &1, %{})})

  defp npc_details(npc_ids, cast) do
    Map.new(npc_ids, fn npc_id ->
      case cast[npc_id] do
        nil -> {npc_id, %{}}
        member -> {npc_id, Cast.details(member)}
      end
    end)
  end

  defp character_summary(character) do
    %{
      "name" => Map.get(character, "name"),
      "vitality" => Map.get(character, "vitality", "ok"),
      "wounds" => Map.get(character, "wounds", 0),
      "wound_max" => Map.get(character, "wound_max", 3),
      "location_id" => Map.get(character, "location_id")
    }
  end

  # The last saved turns. The turn saves after its GM prompt, so the current
  # turn is not in this list: the prompt quotes its line once.
end
