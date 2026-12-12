defmodule TalesForge.GameCharacter.Person do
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
      (`TalesForge.GameCharacter.Relationships`).

  `attrs/2` turns a changed `runtime_state` back into the row's columns.
  """

  alias TalesForge.Schemas
  @columns ~w(location_id mood stock coins relationship_score)

  defstruct [:npc_id, :row, personality: %{}, runtime_state: %{}]

  @typedoc "One pack NPC of a session, read from its character row."
  @type t :: %__MODULE__{
          npc_id: String.t(),
          row: Schemas.GameCharacter.t() | nil,
          personality: map(),
          runtime_state: map()
        }

  @doc """
  The NPC of a character `row`. `memories` is the NPC's memory list for a
  row written before this step, which has none in its `runtime`. `score` is
  its relationship score toward the player character.

      iex> row = %TalesForge.Schemas.GameCharacter{slug: "smith", definition: %{"name" => "Hilde", "skills" => %{"smithing" => 8}},
      ...>   skills: %{"smithing" => 40}, location_id: "smithy", mood: "busy",
      ...>   inventory: [%TalesForge.Schemas.GameCharacter.InventoryItem{id: "nail", name: "Nail", quantity: 3, price_copper: 1}],
      ...>   coins: %{"silver" => 4}, runtime: %{"since_tick" => 7, "memories" => [], "reaction" => %{"emotion" => "calm"}}}
      iex> person = TalesForge.GameCharacter.Person.from_row(row, [], 0.5)
      iex> {person.npc_id, person.personality["skills"], person.runtime_state}
      {"smith", %{"smithing" => 40},
       %{"location_id" => "smithy", "mood" => "busy", "relationship_score" => 0.5, "since_tick" => 7, "memories" => [],
         "stock" => [%{"id" => "nail", "name" => "Nail", "quantity" => 3, "price_copper" => 1}],
         "coins" => %{"silver" => 4}}}
  """
  @spec from_row(Schemas.GameCharacter.t(), [map()], number()) :: t()
  def from_row(%Schemas.GameCharacter{} = row, memories \\ [], score \\ 0.0) do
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

      iex> row = %TalesForge.Schemas.GameCharacter{coins: %{"gold" => 1},
      ...>   runtime: %{"reaction" => %{"emotion" => "calm"}}}
      iex> TalesForge.GameCharacter.Person.attrs(row, %{"location_id" => "inn", "mood" => "glad", "stock" => [],
      ...>   "relationship_score" => 0.1, "memories" => []})
      %{location_id: "inn", mood: "glad", inventory: [], coins: %{"gold" => 1},
        runtime: %{"memories" => [], "reaction" => %{"emotion" => "calm"}}}
  """
  @spec attrs(Schemas.GameCharacter.t(), map()) :: map()
  def attrs(%Schemas.GameCharacter{} = row, runtime_state) do
    %{
      location_id: runtime_state["location_id"],
      mood: runtime_state["mood"],
      inventory: TalesForge.GameCharacter.Attrs.inventory(runtime_state["stock"]),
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

  defp personality(%Schemas.GameCharacter{definition: definition, skills: skills}) do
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
