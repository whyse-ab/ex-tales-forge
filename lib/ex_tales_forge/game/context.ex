defmodule TalesForge.Game.Context do
  @moduledoc """
  Builds what the intent step and the GM see of a game session.

  - `build_intent_context/2`: the facts the intent step validates the
    player's action against (location, exits, present NPCs, their stock,
    the character, valid skills).
  - `build_gm_context/2`: the GM/scene context (rules, intent context, world
    state, the session's cast, opening scene, and the gestures of recent
    turns, `TalesForge.Game.Gestures`). The turn adds `:npc_reactions`, `:world_facts`
    and `:price_lines` before `TalesForge.Prompt.Assemble` turns it into
    messages.

  The people come from the session's cast (`TalesForge.Game.Cast`): pass
  the turn's cast, or the functions load it (`TalesForge.GameCharacter.Store.cast/1`).
  """

  # NON-NEGOTIABLE: Core runtime. Pure Ecto + game logic only.
  # Rules come from Prompts (which may be pack-aware), but state is Ecto.

  alias TalesForge.Game.Arrivals
  alias TalesForge.Game.Cast
  alias TalesForge.Game.Gestures
  alias TalesForge.Game.Mechanics
  alias TalesForge.Game.Perception
  alias TalesForge.Game.Schemas.MechanicalResolution
  alias TalesForge.Game.Turn.NarratedArrival
  alias TalesForge.Game.World
  alias TalesForge.GameCharacter.{Roster, Store}
  alias TalesForge.Repo
  alias TalesForge.Scenes
  alias TalesForge.Schemas.{GameSession, Scene, Turn}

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
    cast = cast || Store.cast(session.id)
    world = session.world_state || %{}
    location_id = Map.get(world, "location_id", "weary_pilgrim")
    location = World.runtime_location(world, location_id)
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
      "recent_turns" => recent_turns(session.id),
      "valid_skills" => valid_skills(),
      # For movement (not printed in the prompt): every place.
      "places" => Map.get(world, "locations") || World.locations()
    })
    |> put_features(world)
    |> put_offer(world)
    |> TalesForge.Locations.Spots.put(world)
  end

  defp valid_skills, do: Mechanics.skill_stat_map() |> Map.keys() |> Enum.sort()

  # The open trade offer the player may answer (TalesForge.Game.Offer).
  defp put_offer(context, %{"open_offer" => %{} = offer}),
    do: Map.put(context, "open_offer", offer)

  defp put_offer(context, _world), do: context

  # The people: who is here, what they sell and their details, and (for
  # movement, not printed in the prompt) where the people who are not here
  # are (TalesForge.Game.Movement).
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

  # With hierarchical locations the exits include the parent and the
  # children (TalesForge.Game.Movement.exits/2).
  defp exits(world, location_id, location) do
    if TalesForge.Game.Movement.tree?(world),
      do: TalesForge.Game.Movement.exits(world, location_id),
      else: Map.get(location, "exits", [])
  end

  # What each present NPC sells: its inventory as a trader (TalesForge.GameCharacter.Roster.traders/2).
  defp npc_stock(session_id, present_npcs) do
    session_id
    |> Roster.traders(present_npcs)
    |> Map.new(fn {npc_id, trader} -> {npc_id, trader.inventory} end)
  end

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
  character, earlier turns, exits, skills). The place and the people are in
  `scene_now_section/1`. The coins and the pack are in `TalesForge.Game.StateFacts`.
  """
  @spec format_intent_context(map()) :: String.t()
  def format_intent_context(context) do
    (place_lines(context) ++
       [
         "Situation:",
         Enum.join(context["situation_lines"] || ["(none)"], "\n"),
         "Character:",
         Jason.encode!(Map.delete(context["character"] || %{}, "location_id"), pretty: true),
         "Earlier turns (already resolved):",
         listed(context["recent_turns"], &"- #{&1["action"]} → #{&1["outcome"]}"),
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
  session's cast; nil loads it. `current` is the player's line of this turn:
  the printed earlier turns leave it out, so the prompt quotes it once.
  """
  @spec build_gm_context(GameSession.t(), Cast.t() | nil, String.t() | nil) :: map()
  def build_gm_context(%GameSession{} = session, cast \\ nil, current \\ nil) do
    cast = cast || Store.cast(session.id)
    intent = build_intent_context(session, cast)
    world = session.world_state || %{}
    adventure_id = Map.get(world, "adventure_id")
    opening = Scenes.opening(session.id)

    %{
      session_id: session.id,
      rules: TalesForge.Game.Prompts.load_rules(adventure_id),
      intent_context: intent,
      formatted_intent:
        intent |> drop_told_blurb(opening) |> drop_current(current) |> format_intent_context(),
      world_state: world,
      cast: cast,
      opening_scene: opening,
      recent_gestures: recent_gestures(session)
    }
  end

  # The opening already told the place's blurb: the GM gets it once.
  defp drop_told_blurb(intent, %Scene{narrative: narrative}) when is_binary(narrative) do
    blurb = intent["location_blurb"]

    if is_binary(blurb) and blurb != "" and String.contains?(narrative, blurb),
      do: Map.delete(intent, "location_blurb"),
      else: intent
  end

  defp drop_told_blurb(intent, _opening), do: intent

  defp drop_current(intent, current) when is_binary(current) do
    action = String.slice(current, 0, 120)
    Map.update(intent, "recent_turns", [], &Enum.reject(&1, fn t -> t["action"] == action end))
  end

  defp drop_current(intent, _current), do: intent

  @doc """
  Gestures and stock lines in the GM narration of the session's last
  `TalesForge.Game.Gestures.recent_turns/0` turns, newest first, which the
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
  `TalesForge.Game.TurnProcessor`: `attempts`, the improvement rolls the rest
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
  path when the safety read labels the message `nefarious`), or nil, which adds
  nothing to the prompt.
  """
  @spec player_request_section(map()) :: String.t() | nil
  def player_request_section(%{player_request: "decline_nefarious"}) do
    """
    ## Player request: decline in character
    The player's message asked for real-world harmful information or help. Do not provide it, not even as part of the story. Have the person addressed (or the narrator) turn it down briefly, in character and in the world's own terms, and keep the scene going.
    """
  end

  def player_request_section(%{clarify: %{} = clarify}), do: clarify_section(clarify)
  def player_request_section(_context), do: nil

  # The player's intent was unclear (`TalesForge.Game.Clarify`): nothing
  # happened, and the person asks, as her patience lets her.
  defp clarify_section(%{"style" => "brusque"} = clarify) do
    """
    ## Player's intent: unclear, nothing happened
    The player said: "#{clarify["words"]}" It was unclear what they meant, so nothing happened: no item and no coins changed hands, and nobody did anything for them. #{asker(clarify)} has little patience for it: give a short, in-character brush-off (e.g. "Speak plainly or move on."), with no list of options. Do not narrate any of the possible meanings as done.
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

  @doc """
  Where the character is and who is with them, plus the move when this
  turn changed the location (`context[:moved_from]`, set by the turn). The
  GM narrates from this place
  and voices only the people present, so it can't answer Osric as Brenna
  after the character has left the inn.
  """
  @spec scene_now_section(map()) :: String.t() | nil
  def scene_now_section(context) do
    world = context.world_state || %{}
    intent = context.intent_context
    here = intent["location_name"] || intent["location_id"]

    [
      "## Scene now",
      "Where: #{here} (#{intent["location_id"]}).",
      "Present: #{present_names(intent)}.",
      NarratedArrival.line(world, Map.get(context, :moved_from), here),
      Arrivals.line(Map.get(context, :arrived), intent),
      "Narrate from this place. Only the people present can speak or act here; anyone else is elsewhere."
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.map_join(&(&1 <> "\n"))
  end

  defp present_names(intent) do
    case intent["present_npcs"] do
      [] ->
        "nobody you need to voice"

      ids ->
        Enum.map_join(ids, ", ", fn id ->
          "#{get_in(intent, ["npc_details", id, "name"]) || id} (#{id})"
        end)
    end
  end

  @doc false
  @spec character_sheet(map() | nil) :: String.t() | nil
  def character_sheet(world) do
    world = world || %{}
    character = Map.get(world, "character", %{})

    """
    ## Session (fixed for this session)
    adventure: #{adventure_id(world)}
    character: #{Map.get(character, "name", "unknown")} (#{Map.get(character, "race", "unknown")})
    """
    |> String.trim()
  end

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
        |> World.runtime_location(exit_id)
        |> Map.get("name")
        |> Kernel.||(place_name(exit_id))

      {exit_id, name}
    end)
  end

  # A session with no cast (an old session with no NPCs) falls back
  # to the default NPCs of the world.
  defp npc_details(npc_ids, cast) when cast == %{},
    do: Map.new(npc_ids, &{&1, Map.get(World.npcs(), &1, %{})})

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

  defp recent_turns(session_id) do
    import Ecto.Query

    Turn
    |> where([t], t.game_session_id == ^session_id)
    |> order_by([t], desc: t.turn_number)
    |> limit(2)
    |> Repo.all()
    |> Enum.reverse()
    |> Enum.map(fn turn ->
      outcome =
        turn.mechanical_resolution
        |> Kernel.||(%{})
        |> Map.get("outcome", "none")

      %{"action" => String.slice(turn.player_action, 0, 120), "outcome" => outcome}
    end)
  end
end
