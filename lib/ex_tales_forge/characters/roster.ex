defmodule TalesForge.Characters.Roster do
  @moduledoc """
  The session's pack NPCs in play: who is present, their memories and
  relationship, and how the GM prompt and the combat rules see them. Seeding is `TalesForge.Characters.Seeding`;
  the world-sim tick and speaking up about a concern are
  `TalesForge.Characters.Initiative`.

  An NPC's live state is its `characters` row (refactor step 10f PR 5),
  read and written as a `TalesForge.Characters.Person` through
  `TalesForge.Characters.People`. Every write runs in the caller's
  transaction, so the turn's NPC updates commit with the turn.
  """

  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Characters.{Memory, People, Person}
  alias TalesForge.Characters.Roster.Seen
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo
  alias TalesForge.Visuals

  defmodule Note do
    @moduledoc """
    A memory for `TalesForge.Characters.Roster.record_memory/1`: the session, the NPC, the
    summary, the world tick and the ids the memory is about (for recall).
    """
    defstruct [:session_id, :npc_id, :summary, :tick, about: []]

    @typedoc "A memory to record for one NPC."
    @type t :: %__MODULE__{
            session_id: String.t(),
            npc_id: String.t() | nil,
            summary: String.t() | nil,
            tick: integer() | nil,
            about: [String.t()]
          }
  end

  @doc """
  Puts the NPCs at the session's place into its `world_state`
  (`"present_npcs"`, `sync_present_npcs/2`) and saves the session.
  """
  @spec refresh_session_world_state(GameSession.t()) ::
          {:ok, GameSession.t()} | {:error, Ecto.Changeset.t()}
  def refresh_session_world_state(%GameSession{} = session) do
    location_id = Map.get(session.world_state, "location_id", "weary_pilgrim")

    world_state =
      Map.put(session.world_state, "present_npcs", sync_present_npcs(session.id, location_id))

    session
    |> GameSession.changeset(%{world_state: world_state})
    |> Repo.update()
  end

  @doc """
  The combat fighter of one NPC (`TalesForge.Game.Rules.Combat`): the stats,
  OCEAN, Maslow level and concerns of its definition (with the
  `Characters.Defaults` already applied), the skills of its row and its
  current concern. Returns nil when the session has no NPC with that id.
  """
  @spec combat_profile(String.t(), String.t()) :: map() | nil
  def combat_profile(session_id, npc_id) do
    case People.get(session_id, npc_id) do
      %Person{} = inst ->
        definition = inst.personality
        runtime = inst.runtime_state

        %{
          "id" => inst.npc_id,
          "name" => Map.get(definition, "name", inst.npc_id),
          "stats" => Map.get(definition, "stats", %{}),
          "skills" => Map.get(definition, "skills", %{}),
          "ocean" =>
            Map.get(definition, "ocean") ||
              get_in(definition, ["motivations", "personality_traits"]) || %{},
          "maslow" => Map.get(definition, "maslow"),
          "concerns" => List.wrap(Map.get(definition, "concerns")),
          "current_concern" => runtime["current_concern"]
        }

      nil ->
        nil
    end
  end

  @doc """
  Adds the memory `note` to its NPC's row (and a memory row for it), unless
  the summary is blank or the session has no such NPC.
  """
  @spec record_memory(Note.t()) :: :ok
  def record_memory(%Note{session_id: session_id, npc_id: npc_id, summary: summary} = note)
      when is_binary(session_id) and is_binary(npc_id) and is_binary(summary) do
    trimmed = String.trim(summary)

    if trimmed == "" do
      :ok
    else
      case People.get(session_id, npc_id) do
        %Person{} = inst -> persist_memory(inst, %{note | summary: trimmed})
        nil -> :ok
      end
    end
  end

  @doc "The ids of the session's NPCs at `location_id`, sorted."
  @spec sync_present_npcs(Ecto.UUID.t(), String.t()) :: [String.t()]
  def sync_present_npcs(session_id, location_id) do
    session_id
    |> People.list()
    |> Enum.filter(fn inst ->
      Map.get(inst.runtime_state, "location_id") == location_id
    end)
    |> Enum.map(& &1.npc_id)
    |> Enum.sort()
  end

  @doc """
  The NPC `inst` as a member of the session's cast
  (`TalesForge.Characters.Cast`, `TalesForge.Characters.Store.cast/1`): `row` (its
  character row as a `GameCharacter`) with the name, role and portrait of
  its definition, its place and mood (`"neutral"` when unset) and its
  current concern.
  """
  @spec cast_member(Person.t(), GameCharacter.t() | nil, String.t() | nil) :: GameCharacter.t()
  def cast_member(%Person{} = inst, row, adventure_id \\ nil) do
    definition = inst.personality
    runtime = inst.runtime_state
    member = row || %GameCharacter{}

    portrait_url = Visuals.portrait_for(definition["portrait_url"], adventure_id, inst.npc_id)

    %GameCharacter{
      member
      | slug: inst.npc_id,
        name: Map.get(definition, "name", inst.npc_id),
        role: Map.get(definition, "role", "present"),
        location_id: Map.get(runtime, "location_id"),
        mood: Map.get(runtime, "mood", "neutral"),
        runtime: Map.take(runtime, ["current_concern"]),
        extra: portrait(portrait_url)
    }
  end

  defp portrait(nil), do: %{}
  defp portrait(url), do: %{"portrait_url" => url}

  @doc """
  The GM prompt section of the present people, as the player character sees
  them (`TalesForge.Characters.Roster.Seen`, #1029). `:strangers` are the
  people that the character does not know by name, by slug (#1023). `:ask`
  is the `/ask` of the turn, for the refused ask of an NPC.
  """
  @spec format_gm_sections(Ecto.UUID.t(), [String.t()], keyword()) :: String.t()
  def format_gm_sections(session_id, present_npc_ids, opts \\ []) do
    people =
      for %Person{npc_id: id} = inst <- People.list(session_id), id in present_npc_ids, do: inst

    """
    ## Present people (as the character sees them)
    #{Jason.encode!(Seen.blocks(people, opts[:strangers] || %{}, opts[:ask]), pretty: true)}
    """
  end

  defp persist_memory(%Person{} = inst, %Note{summary: summary, tick: world_tick, about: about}) do
    entry = %{
      "summary" => summary,
      "tick" => world_tick,
      "at" => DateTime.utc_now() |> DateTime.to_iso8601()
    }

    memories =
      inst.runtime_state
      |> Map.get("memories", [])
      |> Kernel.++([entry])
      |> Enum.take(-Memory.Rows.limit())

    %Person{row: row} = People.update!(inst, Map.put(inst.runtime_state, "memories", memories))
    Memory.Rows.add!(row, entry, about)
  end
end
