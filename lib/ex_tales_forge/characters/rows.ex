defmodule TalesForge.Characters.Person do
  @moduledoc """
  A pack NPC as the NPC runtime reads and writes it, from its `characters`
  row (refactor step 10f PR 5):

    * `personality` is the authored definition (`characters.definition`)
      with the skills from the `skills` column, the only up-to-date copy
      (the definition keeps the scale it was first written with);
    * `runtime_state` is one map of the NPC's state: the row's `runtime`
      plus `"location_id"`, `"mood"`, `"stock"` (the `inventory`),
      `"coins"` (its purse), which have columns of their own, and
      `"relationship_score"` (its score toward the player character), which
      is read from its relationship fact and never stored in the row
      (`TalesForge.Characters.Memory.Relationships`).

  `attrs/2` turns a changed `runtime_state` back into the row's columns.
  """

  alias TalesForge.Characters
  @columns ~w(location_id mood stock coins relationship_score)

  defstruct [:npc_id, :row, personality: %{}, runtime_state: %{}]

  @typedoc "One pack NPC of a session, read from its character row."
  @type t :: %__MODULE__{
          npc_id: String.t(),
          row: Characters.Schemas.GameCharacter.t() | nil,
          personality: map(),
          runtime_state: map()
        }

  @doc """
  The NPC of a character `row`. `memories` is the NPC's memory list for a
  row written before this step, which has none in its `runtime`. `score` is
  its relationship score toward the player character.

      iex> row = %TalesForge.Characters.Schemas.GameCharacter{slug: "smith", definition: %{"name" => "Hilde", "skills" => %{"smithing" => 8}},
      ...>   skills: %{"smithing" => 40}, location_id: "smithy", mood: "busy",
      ...>   inventory: [%TalesForge.Schemas.GameCharacter.InventoryItem{id: "nail", name: "Nail", quantity: 3, price_copper: 1}],
      ...>   coins: %{"silver" => 4}, runtime: %{"since_tick" => 7, "memories" => [], "reaction" => %{"emotion" => "calm"}}}
      iex> person = TalesForge.Characters.Person.from_row(row, [], 0.5)
      iex> {person.npc_id, person.personality["skills"], person.runtime_state}
      {"smith", %{"smithing" => 40},
       %{"location_id" => "smithy", "mood" => "busy", "relationship_score" => 0.5, "since_tick" => 7, "memories" => [],
         "stock" => [%{"id" => "nail", "name" => "Nail", "quantity" => 3, "price_copper" => 1}],
         "coins" => %{"silver" => 4}}}
  """
  @spec from_row(Characters.Schemas.GameCharacter.t(), [map()], number()) :: t()
  def from_row(%Characters.Schemas.GameCharacter{} = row, memories \\ [], score \\ 0.0) do
    runtime = Map.delete(row.runtime || %{}, "reaction")

    %__MODULE__{
      npc_id: row.slug,
      row: row,
      personality: personality(row),
      runtime_state:
        runtime
        |> Map.put_new("memories", memories)
        |> Map.merge(%{
          "location_id" => row.location_id,
          "mood" => row.mood,
          "stock" => Enum.map(row.inventory || [], &item/1),
          "coins" => row.coins || %{},
          "relationship_score" => score
        })
    }
  end

  @doc """
  The row columns for the NPC's `runtime_state`: place, mood, stock,
  purse (the row's when the state has none) and the rest as `runtime`,
  which keeps the row's gut reaction. The relationship score is not a
  column: `relationship_score` leaves the state.

      iex> row = %TalesForge.Characters.Schemas.GameCharacter{coins: %{"gold" => 1},
      ...>   runtime: %{"reaction" => %{"emotion" => "calm"}}}
      iex> TalesForge.Characters.Person.attrs(row, %{"location_id" => "inn", "mood" => "glad", "stock" => [],
      ...>   "relationship_score" => 0.1, "memories" => []})
      %{location_id: "inn", mood: "glad", inventory: [], coins: %{"gold" => 1},
        runtime: %{"memories" => [], "reaction" => %{"emotion" => "calm"}}}
  """
  @spec attrs(Characters.Schemas.GameCharacter.t(), map()) :: map()
  def attrs(%Characters.Schemas.GameCharacter{} = row, runtime_state) do
    %{
      location_id: runtime_state["location_id"],
      mood: runtime_state["mood"],
      inventory: TalesForge.Characters.Attrs.inventory(runtime_state["stock"]),
      coins: Map.get(runtime_state, "coins", row.coins),
      runtime:
        runtime_state
        |> Map.drop(@columns)
        |> put_reaction((row.runtime || %{})["reaction"])
    }
  end

  @doc "The runtime keys that are columns of the row, not in its `runtime`."
  @spec columns() :: [String.t()]
  def columns, do: @columns

  defp personality(%Characters.Schemas.GameCharacter{definition: definition, skills: skills}) do
    definition = definition || %{}

    if skills in [nil, %{}] and not Map.has_key?(definition, "skills"),
      do: definition,
      else: Map.put(definition, "skills", skills || %{})
  end

  defp put_reaction(runtime, reaction) when is_map(reaction),
    do: Map.put(runtime, "reaction", reaction)

  defp put_reaction(runtime, _reaction), do: runtime

  # A stock item as the NPC runtime has it: string keys, no unset fields.
  defp item(%{__struct__: _} = item), do: item |> Map.from_struct() |> item()

  defp item(item) when is_map(item),
    do: for({k, v} <- item, not is_nil(v), into: %{}, do: {to_string(k), v})
end

defmodule TalesForge.Characters.Rows do
  @moduledoc """
  The store of the pack NPCs: their `characters` rows (controller `gm`,
  origin `pack`), read and written as `TalesForge.Characters.Person`s (refactor
  step 10f PR 5).

  A row written before this step has no memory list in its `runtime`; its
  memories are read from their `character_memories` rows
  (`TalesForge.Characters.Memory.Rows.old/1`). The next write keeps them in the row.
  """

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Characters.{Attrs, Memory, Person}
  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Repo
  @goods ~w(stock coins)

  @doc "The session's pack NPCs, by slug."
  @spec list(Ecto.UUID.t()) :: [Person.t()]
  def list(session_id), do: session_id |> query() |> people()

  @doc "The pack NPCs of the sessions `session_ids`, by session and slug."
  @spec list_many([Ecto.UUID.t()]) :: [Person.t()]
  def list_many(session_ids) when is_list(session_ids) do
    Characters.Schemas.GameCharacter
    |> where([c], c.game_session_id in ^session_ids)
    |> pack()
    |> order_by([c], asc: c.game_session_id)
    |> people()
  end

  defp people(query) do
    rows = query |> order_by([c], asc: c.slug) |> Repo.all()
    memories = Memory.Rows.old(rows)
    scores = Relationships.toward_player(Enum.map(rows, & &1.id))

    Enum.map(
      rows,
      &Person.from_row(&1, Map.get(memories, &1.id, []), Map.get(scores, &1.id, 0.0))
    )
  end

  @doc "One pack NPC of the session, or nil."
  @spec get(Ecto.UUID.t(), String.t()) :: Person.t() | nil
  def get(session_id, npc_id) when is_binary(npc_id),
    do: session_id |> query() |> where([c], c.slug == ^npc_id) |> people() |> List.first()

  def get(_session_id, _npc_id), do: nil

  @doc "The slugs of the session's pack NPCs."
  @spec slugs(Ecto.UUID.t()) :: [String.t()]
  def slugs(session_id),
    do: session_id |> query() |> select([c], c.slug) |> order_by([c], asc: c.slug) |> Repo.all()

  @doc """
  Saves `runtime_state` as the NPC's state (`TalesForge.Characters.Person.attrs/2`),
  except its goods: the stock and the coins stay as the row has them, since
  only a trade moves them (`put_goods!/2`). The relationship score is not
  saved here (`TalesForge.Characters.Memory.Relationships`).
  """
  @spec update!(Person.t(), map()) :: Person.t()
  def update!(%Person{} = person, runtime_state) do
    row = person |> changeset(runtime_state) |> Repo.update!()
    %Person{person | row: row, runtime_state: keep_goods(runtime_state, person)}
  end

  @doc "The changeset of `update!/2` (the state without the goods), for a Multi."
  @spec changeset(Person.t(), map()) :: Ecto.Changeset.t()
  def changeset(%Person{row: row} = person, runtime_state) do
    attrs = Person.attrs(row, keep_goods(runtime_state, person))
    Characters.Schemas.GameCharacter.changeset(row, Map.drop(attrs, [:inventory, :coins]))
  end

  @doc """
  Saves the inventory and the coins of `trader` (the NPC after a trade,
  `TalesForge.Characters.Roster.traders/2`) as the NPC's stock and purse, and nothing
  else: the one write of an NPC's goods in a turn.
  """
  @spec put_goods!(Person.t(), GameCharacter.t()) :: Person.t()
  def put_goods!(%Person{row: row} = person, %GameCharacter{inventory: inventory, coins: coins}) do
    row =
      row
      |> Characters.Schemas.GameCharacter.changeset(%{
        inventory: Attrs.inventory(inventory),
        coins: coins
      })
      |> Repo.update!()

    goods = %{"stock" => inventory, "coins" => coins}
    %Person{person | row: row, runtime_state: Map.merge(person.runtime_state, goods)}
  end

  @doc """
  The changeset of an admin's edit of the NPC's whole state, goods
  included. The row's lock version is checked: `Repo.update/2` with
  `stale_error_field: :lock_version` returns an error, not a raise, when
  the row changed after `person` was read.
  """
  @spec edit_changeset(Person.t(), map()) :: Ecto.Changeset.t()
  def edit_changeset(%Person{row: row}, runtime_state),
    do: Characters.Schemas.GameCharacter.changeset(row, Person.attrs(row, runtime_state))

  defp keep_goods(runtime_state, %Person{runtime_state: read}),
    do: Map.merge(runtime_state, Map.take(read, @goods))

  defp query(session_id),
    do: Characters.Schemas.GameCharacter |> where([c], c.game_session_id == ^session_id) |> pack()

  defp pack(query),
    do: where(query, [c], c.controller == "gm" and fragment("?->>'source' = 'pack'", c.origin))
end

defmodule TalesForge.Characters.Memory.Rows do
  @moduledoc """
  A pack NPC's memories as `character_memories` rows (kind `memory`, no
  event, not about anyone).

  Each memory recorded in the NPC's row is mirrored to one (`add!/2`). A
  row written before refactor step 10f PR 5, which has no memory list in
  its `runtime`, reads its newest `limit/0` from them (`old/1`).
  """

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Characters.Memory
  alias TalesForge.Repo

  @limit 20

  @doc "The number of memories an NPC keeps in its row."
  @spec limit() :: pos_integer()
  def limit, do: @limit

  @doc """
  Adds a memory row to `row` for `entry` (a memory of the NPC's runtime
  list) unless it already has one with that tick and text. `about` is the
  ids the memory is about (for recall).
  """
  @spec add!(Characters.Schemas.GameCharacter.t(), map(), [String.t()]) :: :ok
  def add!(%Characters.Schemas.GameCharacter{id: id}, %{"summary" => text} = entry, about \\ []) do
    tick = entry["tick"]

    known? =
      Memory.Entry
      |> where([m], m.character_id == ^id and m.text == ^text)
      |> where_tick(tick)
      |> Repo.exists?()

    unless known? do
      %Memory.Entry{}
      |> Memory.Entry.changeset(%{
        character_id: id,
        kind: "memory",
        text: text,
        tick: tick,
        about: about
      })
      |> Repo.insert!()
    end

    :ok
  end

  @doc """
  The memories of the `rows` written before their runtime kept them, by row
  id, oldest first; rows that keep their own are left out.
  """
  @spec old([Characters.Schemas.GameCharacter.t()]) :: %{Ecto.UUID.t() => [map()]}
  def old(rows) do
    case for(
           %Characters.Schemas.GameCharacter{runtime: runtime, id: id} <- rows,
           not kept?(runtime),
           do: id
         ) do
      [] -> %{}
      ids -> mirrored(ids)
    end
  end

  defp where_tick(query, tick) when is_integer(tick), do: where(query, [m], m.tick == ^tick)
  defp where_tick(query, _tick), do: where(query, [m], is_nil(m.tick))

  defp kept?(runtime), do: is_map(runtime) and Map.has_key?(runtime, "memories")

  defp mirrored(ids) do
    Memory.Entry
    |> where([m], m.character_id in ^ids and m.kind == "memory" and is_nil(m.session_event_id))
    |> where([m], fragment("cardinality(?) = 0", m.about))
    |> order_by([m], desc: m.tick, desc: m.inserted_at)
    |> Repo.all()
    |> Enum.group_by(& &1.character_id)
    |> Map.new(fn {id, memories} ->
      {id, memories |> Enum.take(@limit) |> Enum.reverse() |> Enum.map(&entry/1)}
    end)
  end

  defp entry(%Memory.Entry{} = memory) do
    %{"summary" => memory.text, "tick" => memory.tick}
    |> put_set("felt", memory.felt)
    |> put_set("secret", if(memory.secret, do: true))
  end

  defp put_set(map, _key, nil), do: map
  defp put_set(map, key, value), do: Map.put(map, key, value)
end
