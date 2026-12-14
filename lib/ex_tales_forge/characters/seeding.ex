defmodule TalesForge.Characters.Seeding do
  @moduledoc """
  Seeds a session's pack NPCs: one `characters` row each, from the pack
  (tin_valley) or the `priv/npcs` files, with its definition and first
  runtime state (`TalesForge.Characters.Seed`).
  """

  alias TalesForge.Characters
  alias TalesForge.Characters.{Defaults, Person, Psyche, Seed}
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo
  alias TalesForge.World.Clock
  alias TalesForge.World.Features
  alias TalesForge.World.Pack

  @doc """
  Seeds the session's NPCs (their character rows) from the pack (tin_valley) or the
  `priv/npcs` files. Definitions with a `derive` block get their defaults from
  `TalesForge.Characters.Defaults` (skills on the PC scale, stats, OCEAN), seeded
  per session and NPC; the authored keys stay as overrides.
  """
  @spec seed_session(GameSession.t()) :: :ok
  def seed_session(%{id: session_id, world_state: world_state}) do
    adventure_id = Map.get(world_state, "adventure_id")
    world_tick = Map.get(world_state, "world_tick", Clock.default_start_tick())
    rules = Defaults.rules(adventure_id)

    definitions =
      case adventure_id do
        "tin_valley" ->
          Pack.load("tin_valley", Features.of(world_state)).npcs

        _ ->
          load_definitions_from_files(rules)
      end

    Enum.each(definitions, fn definition ->
      npc_id = Map.get(definition, "id") || Map.get(definition, :id)

      if npc_id do
        npc_id = to_string(npc_id)
        definition = Defaults.apply(definition, rules, Defaults.seed(session_id, npc_id))
        insert_row!(%{session_id: session_id, world_tick: world_tick}, npc_id, definition)
      end
    end)

    :ok
  end

  defp load_definitions_from_files(rules) do
    npc_dir()
    |> File.ls!()
    |> Enum.filter(&String.ends_with?(&1, ".json"))
    |> Enum.map(fn file ->
      source = "priv/npcs/#{file}"
      definition = load_definition_file(file)
      Psyche.validate!(definition, source)
      validate_derive!(definition, rules, source)
      definition
    end)
  end

  defp validate_derive!(%{"derive" => inputs}, rules, source),
    do: Defaults.validate_inputs!(inputs, rules, source)

  defp validate_derive!(_definition, _rules, _source), do: :ok

  # `seed` has the session id and the world tick the session starts at. The
  # player character's relationship has no fact yet and reads as 0.0.
  defp insert_row!(%{session_id: session_id, world_tick: world_tick}, npc_id, definition) do
    location_id = Map.get(definition, "default_location_id", "weary_pilgrim")

    runtime =
      %{
        "location_id" => location_id,
        "mood" => get_in(definition, ["motivations", "mood"]) || "neutral",
        "memories" => [],
        "since_tick" => world_tick,
        "stock" => seed_stock(definition),
        "resources" => definition["resources"] || %{},
        "public_facts" => definition["public_facts"] || []
      }
      |> maybe_seed_concern_tick(definition, world_tick)

    attrs =
      %Person{npc_id: npc_id, personality: definition, runtime_state: runtime}
      |> Seed.attrs(world_tick)
      |> Map.put(:game_session_id, session_id)

    %Characters.Schemas.GameCharacter{}
    |> Characters.Schemas.GameCharacter.changeset(attrs)
    |> Repo.insert!(on_conflict: :nothing, conflict_target: [:game_session_id, :slug])
  end

  defp maybe_seed_concern_tick(runtime, definition, world_tick) do
    case get_in(definition, ["motivations", "current_concern"]) do
      %{} = concern ->
        Map.put(runtime, "current_concern", Map.put(concern, "since_tick", world_tick))

      _ ->
        runtime
    end
  end

  defp seed_stock(definition) do
    definition
    |> Map.get("stock", [])
    |> TalesForge.Game.Trade.Inventory.normalize_stock()
  end

  defp load_definition_file(file) do
    npc_dir()
    |> Path.join(file)
    |> File.read!()
    |> Jason.decode!()
  end

  # Resolved at runtime (not a module attribute): in a release priv is not at its build path.
  defp npc_dir, do: Path.join(:code.priv_dir(:ex_tales_forge), "npcs")
end

defmodule TalesForge.Characters.Seed do
  @moduledoc """
  The `characters` row of a pack NPC when a session is seeded
  (`TalesForge.Characters.Seeding.seed_session/1`): its definition and first runtime
  state as columns.
  """

  alias TalesForge.Characters
  alias TalesForge.Characters.{Attrs, Person, Psyche}

  @maslow_by_need %{
    "survival" => "physiological",
    "physiological" => "physiological",
    "safety" => "safety",
    "belonging" => "belonging",
    "love" => "belonging",
    "esteem" => "esteem",
    "self_actualisation" => "self_actualisation",
    "self_actualization" => "self_actualisation"
  }

  @doc """
  Character attrs for a pack NPC (controller `gm`) seeded with its
  definition and first runtime state (`TalesForge.Characters.Seeding.seed_session/1`).
  Stats default to 10 and OCEAN to 5 when the definition has none; without
  `maslow` the Maslow level is read from `motivations.primary_need`, else
  `"safety"`. The relationship to the player character starts as no fact,
  which reads as 0.0 (`TalesForge.Characters.Memory.Relationships`).
  """
  @spec attrs(Person.t(), integer()) :: map()
  def attrs(%Person{} = inst, tick) do
    definition = inst.personality
    runtime = inst.runtime_state

    inst
    |> npc_identity(definition)
    |> Map.merge(%{
      location_id: runtime["location_id"] || definition["default_location_id"],
      stats: Characters.Schemas.Stats.from_sheet(definition["stats"]),
      skills: Attrs.int_map(definition["skills"]),
      ocean: Psyche.ocean_source(definition),
      maslow_level: maslow_level(definition),
      maslow_since_tick: tick,
      concerns: npc_concerns(definition, runtime, tick),
      inventory: Attrs.inventory(runtime["stock"]),
      coins: definition["coins"] || %{},
      mood: runtime["mood"],
      runtime: Map.drop(runtime, Person.columns())
    })
  end

  # Who the NPC is: the columns set from its definition.
  defp npc_identity(%Person{npc_id: npc_id}, definition) do
    %{
      slug: npc_id,
      controller: "gm",
      controller_ref: nil,
      owner_player_id: nil,
      origin: %{"source" => "pack", "definition_id" => npc_id},
      definition: definition,
      name: definition["name"] || npc_id,
      race: definition["race"],
      role: definition["role"]
    }
  end

  defp maslow_level(definition) do
    definition["maslow"] ||
      Map.get(@maslow_by_need, get_in(definition, ["motivations", "primary_need"])) ||
      "safety"
  end

  # Sessions from before the pack levers have no `concerns`: use the
  # current_concern so the row still says what the NPC is after.
  defp npc_concerns(%{"concerns" => list}, _runtime, tick) when is_list(list),
    do: Attrs.concerns(list, tick)

  defp npc_concerns(_definition, runtime, tick) do
    case runtime["current_concern"] do
      %{"focus" => focus} = c when is_binary(focus) and focus != "" ->
        [
          %{
            "text" => focus,
            "focus" => focus,
            "priority" => clamp_priority(c["priority"]),
            "since_tick" => c["since_tick"] || tick
          }
        ]

      _ ->
        []
    end
  end

  defp clamp_priority(p) when is_integer(p), do: p |> max(1) |> min(10)
  defp clamp_priority(_), do: 5
end
