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

  alias TalesForge.Characters.Cast.FirstMeeting
  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Characters.{Memory, People, Person}
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Roster.Hooks
  alias TalesForge.Characters.Roster.Strangers
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo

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

  # The present NPCs, each with its score toward the player character. The
  # score is read from its fact when the prompt is built.
  defp present(session_id, present_npc_ids) do
    player = Relationships.player_id(session_id)

    for %Person{npc_id: id, row: row} = inst <- People.list(session_id),
        id in present_npc_ids,
        do: {inst, Relationships.score(row.id, player)}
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
  @spec cast_member(Person.t(), GameCharacter.t() | nil) :: GameCharacter.t()
  def cast_member(%Person{} = inst, row) do
    definition = inst.personality
    runtime = inst.runtime_state
    member = row || %GameCharacter{}

    %GameCharacter{
      member
      | slug: inst.npc_id,
        name: Map.get(definition, "name", inst.npc_id),
        role: Map.get(definition, "role", "present"),
        location_id: Map.get(runtime, "location_id"),
        mood: Map.get(runtime, "mood", "neutral"),
        runtime: Map.take(runtime, ["current_concern"]),
        extra: portrait(definition["portrait_url"])
    }
  end

  defp portrait(nil), do: %{}
  defp portrait(url), do: %{"portrait_url" => url}

  @doc """
  The GM prompt sections for the present NPCs. Each NPC gets `"meeting"`
  (`TalesForge.Characters.Cast.FirstMeeting`: first meeting or has met) and the GM
  gets the first-meeting rule. `:character` is the character's name. `:stock`
  is each NPC's stock on the chronicle, by slug (#920). `:strangers` are the
  people that the character does not know by name, by slug (#1023): the
  block of a stranger has its handle as `"id"` and its real name only in
  `"own_name"`, and the first-meeting rule gives it by appearance.
  """
  @spec format_gm_sections(Ecto.UUID.t(), [String.t()], keyword()) :: String.t()
  def format_gm_sections(session_id, present_npc_ids, opts \\ []) do
    present = present(session_id, present_npc_ids)
    strangers = opts[:strangers] || %{}
    meeting = FirstMeeting.mark(present, opts[:character])

    contexts =
      Enum.map(present, fn {inst, score} ->
        stock = {stock_of(opts, inst.npc_id), opts[:hooks]}

        inst
        |> prompt_npc_context(score, stock)
        |> Map.put("meeting", to_string(meeting[inst.npc_id]))
      end)

    """
    ## Present NPCs (merged definition + runtime)
    #{Jason.encode!(Strangers.blocks(contexts, strangers), pretty: true)}
    """ <> Strangers.meeting_rule(contexts, meeting, strangers)
  end

  @doc """
  The NPC Actor sheet of the one NPC `npc_id` (decision 0068), or nil when the
  session has no such NPC. The sheet has only this NPC's own mind: its name,
  looks, OCEAN traits, Maslow level, mood, concerns, stock, hooks, memories
  (secret memories too) and whether it has met the character. The options are
  as in `format_gm_sections/3`, plus `:inventory`, the items that the NPC
  carries.
  """
  @spec format_actor_sheet(Ecto.UUID.t(), String.t(), keyword()) :: String.t() | nil
  def format_actor_sheet(session_id, npc_id, opts \\ []) do
    case present(session_id, [npc_id]) do
      [{inst, score}] -> "## You\n" <> Jason.encode!(actor_sheet(inst, score, opts), pretty: true)
      [] -> nil
    end
  end

  defp actor_sheet(%Person{} = inst, score, opts) do
    definition = inst.personality
    meeting = FirstMeeting.mark([{inst, score}], opts[:character])

    inst
    |> prompt_npc_context(score, {stock_of(opts, inst.npc_id), opts[:hooks]})
    |> Map.drop(["personality_traits", "allowed_moves", "heard", "asked"])
    |> Map.merge(%{
      "ocean" => definition["ocean"] || get_in(definition, ["motivations", "personality_traits"]),
      "maslow" => definition["maslow"],
      "concerns" => Enum.map(List.wrap(definition["concerns"]), & &1["text"]),
      "inventory" => Enum.map(List.wrap(opts[:inventory]), &Map.take(&1, [:name, :quantity])),
      "memories" =>
        Enum.map(inst.runtime_state["memories"] || [], &Map.take(&1, ~w(summary felt secret))),
      "meeting" => to_string(meeting[inst.npc_id])
    })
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

  defp stock_of(opts, npc_id), do: opts |> Keyword.get(:stock, %{}) |> Map.get(npc_id, [])

  # `stock` is the NPC's stock on the chronicle (#920): a list, or
  # `{list, hooks}`, where `hooks` is the chronicle view of the NPC's hooks and
  # allowed moves (#899, `Roster.Hooks`).
  defp prompt_npc_context(%Person{} = inst, score, {stock, hooks}),
    do: inst |> prompt_npc_context(score, stock) |> Hooks.put(inst.personality["hooks"], hooks)

  defp prompt_npc_context(%Person{} = inst, score, stock) do
    definition = inst.personality
    runtime = inst.runtime_state
    concern = runtime["current_concern"] || %{}
    motivations = definition["motivations"] || %{}

    %{
      "id" => inst.npc_id,
      "name" => Map.get(definition, "name", inst.npc_id),
      "role" => Map.get(definition, "role"),
      "appearance" => Map.get(definition, "appearance"),
      "personality" => Map.get(definition, "personality"),
      "personality_traits" => motivations["personality_traits"],
      "mood" => runtime["mood"],
      "relationship" => score,
      "stock" => visible_stock(stock),
      "concern_focus" => concern["focus"]
    }
    |> Hooks.put(definition["hooks"], nil)
  end

  defp visible_stock(stock) do
    stock
    |> List.wrap()
    |> Enum.map(&Map.take(&1, ["id", "name", "price_copper", "quantity"]))
  end
end
