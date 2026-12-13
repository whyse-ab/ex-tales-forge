defmodule TalesForge.World.Canon.Difference do
  @moduledoc """
  One difference between a session and its seed.

  Kinds:

  - `:new_place`: the session has a place that the seed does not have.
  - `:changed_place`: the session and the seed give a place a different
    name or different exits.
  - `:new_entity`: the session has an NPC that the seed does not have.
  - `:new_fact`: the session holds a typed fact on a known entity, and the
    seed does not have that fact.
  - `:free_text`: the session holds a fact on an entity that neither the
    seed nor the session structure knows. The classifier gives it a `label`.

  `key` is stable for the same difference, so a founder decision stays on
  the row when the review runs again.
  """

  @kinds [:new_place, :changed_place, :new_entity, :new_fact, :free_text]
  @labels ~w(new_npc changed_place conflict other)

  @type kind :: :new_place | :changed_place | :new_entity | :new_fact | :free_text

  @type t :: %__MODULE__{
          key: String.t() | nil,
          kind: kind(),
          entity_id: String.t(),
          summary: String.t(),
          seed: map() | nil,
          session: map() | nil,
          label: String.t() | nil
        }

  @enforce_keys [:kind, :entity_id, :summary]
  defstruct [:kind, :entity_id, :summary, key: nil, seed: nil, session: nil, label: nil]

  @doc "The difference kinds, in list order."
  @spec kinds() :: [kind()]
  def kinds, do: @kinds

  @doc "The labels that the classifier can give to a `:free_text` difference."
  @spec labels() :: [String.t()]
  def labels, do: @labels

  @doc "Makes a difference: sets its key from the kind, the entity id and the session data."
  @spec new(t()) :: t()
  def new(%__MODULE__{kind: kind, entity_id: entity_id, session: session} = d)
      when kind in @kinds do
    digest =
      :crypto.hash(:sha256, :erlang.term_to_binary({entity_id, session}))
      |> Base.encode16(case: :lower)
      |> binary_part(0, 12)

    %{d | key: "#{kind}:#{entity_id}:#{digest}"}
  end

  @doc "A plain map of the difference, for storage with a founder decision."
  @spec to_map(t()) :: map()
  def to_map(%__MODULE__{} = d) do
    %{
      "key" => d.key,
      "kind" => Atom.to_string(d.kind),
      "entity_id" => d.entity_id,
      "summary" => d.summary,
      "seed" => d.seed,
      "session" => d.session,
      "label" => d.label
    }
  end
end

defmodule TalesForge.World.Canon.SessionSnapshot do
  @moduledoc """
  The session side of the review: the places, the NPC ids and the stored
  `world_fact` events of one game session, as plain data.

  `from_session/1` reads the database. `TalesForge.World.Canon.Diff` uses the
  struct and does no reads.
  """
  alias TalesForge.Characters

  alias TalesForge.Turn.Schemas.GameSession
  alias TalesForge.World

  @type t :: %__MODULE__{
          session_id: String.t() | nil,
          adventure_id: String.t() | nil,
          places: %{String.t() => map()},
          npc_ids: [String.t()],
          npc_names: %{String.t() => String.t()},
          facts: %{String.t() => [map()]}
        }

  defstruct session_id: nil,
            adventure_id: nil,
            places: %{},
            npc_ids: [],
            npc_names: %{},
            facts: %{}

  @doc "Reads one session from the database."
  @spec from_session(GameSession.t()) :: t()
  def from_session(%GameSession{} = session) do
    world = session.world_state || %{}
    instances = Characters.list(session.id)

    names =
      Map.new(instances, fn inst ->
        {inst.npc_id, get_in(inst.personality, ["name"]) || inst.npc_id}
      end)

    %__MODULE__{
      session_id: session.id,
      adventure_id: world["adventure_id"],
      places: world["locations"] || %{},
      npc_ids:
        (Map.keys(names) ++ List.wrap(world["present_npcs"])) |> Enum.uniq() |> Enum.sort(),
      npc_names: names,
      facts: World.stored_facts(session.id)
    }
  end
end

defmodule TalesForge.World.Canon.Diff do
  @moduledoc """
  The pure diff of one session against its seed.

  `diff/2` compares places, entity ids and typed `world_fact` rows. It reads
  no files and no database, and it calls no model. Facts on an entity that
  neither side knows become `:free_text` differences, and
  `TalesForge.World.Canon.Classifier` labels them later.
  """

  alias TalesForge.World.Canon.{Difference, Seed, SessionSnapshot}

  @doc "Returns the differences, sorted by kind and then by entity id."
  @spec diff(SessionSnapshot.t(), Seed.t()) :: [Difference.t()]
  def diff(%SessionSnapshot{} = session, %Seed{} = seed) do
    (places(session, seed) ++ entities(session, seed) ++ facts(session, seed))
    |> Enum.sort_by(&{kind_rank(&1.kind), &1.entity_id, &1.key})
  end

  defp places(session, seed) do
    session.places
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.flat_map(fn {id, loc} ->
      now = Seed.place(loc)

      case Map.fetch(seed.places, id) do
        :error ->
          [
            Difference.new(%Difference{
              kind: :new_place,
              entity_id: id,
              summary: "New place: #{now.name || id}",
              session: place_map(now)
            })
          ]

        {:ok, ^now} ->
          []

        {:ok, before} ->
          [
            Difference.new(%Difference{
              kind: :changed_place,
              entity_id: id,
              summary: changed_summary(id, before, now),
              seed: place_map(before),
              session: place_map(now)
            })
          ]
      end
    end)
  end

  defp changed_summary(id, before, now) do
    parts =
      [
        before.name != now.name && "name #{before.name} → #{now.name}",
        before.exits != now.exits &&
          "exits #{Enum.join(before.exits, ", ")} → #{Enum.join(now.exits, ", ")}"
      ]
      |> Enum.filter(& &1)

    "Changed place #{now.name || id}: #{Enum.join(parts, "; ")}"
  end

  defp place_map(place), do: %{"name" => place.name, "exits" => place.exits}

  defp entities(session, seed) do
    session.npc_ids
    |> Enum.reject(&Map.has_key?(seed.entities, &1))
    |> Enum.map(fn id ->
      name = Map.get(session.npc_names, id, id)

      Difference.new(%Difference{
        kind: :new_entity,
        entity_id: id,
        summary: "New NPC: #{name}",
        session: %{"name" => name}
      })
    end)
  end

  defp facts(session, seed) do
    session.facts
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.flat_map(fn {entity_id, facts} ->
      known = known?(entity_id, session, seed)
      seed_facts = get_in(seed.entities, [entity_id, :facts]) || []

      facts
      |> Enum.uniq_by(&Seed.normalize(&1["text"]))
      |> Enum.reject(&(Seed.normalize(&1["text"]) in seed_facts))
      |> Enum.map(&fact_difference(&1, entity_id, known))
    end)
  end

  defp known?(id, session, seed) do
    Map.has_key?(seed.entities, id) or Map.has_key?(seed.places, id) or
      Map.has_key?(session.places, id) or id in session.npc_ids
  end

  defp fact_difference(fact, entity_id, known) do
    kind = if known, do: :new_fact, else: :free_text
    typed = Map.take(fact, ~w(kind text turn))
    prefix = if known, do: "New #{typed["kind"] || "fact"} on #{entity_id}", else: entity_id

    Difference.new(%Difference{
      kind: kind,
      entity_id: entity_id,
      summary: "#{prefix}: #{typed["text"]}",
      session: typed
    })
  end

  defp kind_rank(kind), do: Enum.find_index(Difference.kinds(), &(&1 == kind))
end
