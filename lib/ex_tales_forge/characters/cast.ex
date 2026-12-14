defmodule TalesForge.Characters.Cast do
  @moduledoc """
  The session's GM characters as one map, slug to `%TalesForge.Characters.GameCharacter{}`:
  the NPCs and the minor foes (refactor step 10f PR 4). It replaces
  `world_state["npc_state"]` and `"npc_moods"`, which are no longer read or
  written. `TalesForge.Characters.cast/1` loads it from the `characters`
  rows (a pack NPC's state is its row since step 10f PR 5); the turn changes it (a wound, a new minor foe, a gut
  reaction) and `TalesForge.Characters.persist_turn/2` saves it on the rows.

  A leaf module of pure helpers: a minor foe is a character like any other
  here, and nothing reads its `lifetime`.
  """

  alias TalesForge.Characters.GameCharacter

  @typedoc "The GM characters of a session by slug."
  @type t :: %{String.t() => GameCharacter.t()}

  @doc """
  True when the character `id` is dead.

      iex> cast = %{"marta_kellen" => %TalesForge.Characters.GameCharacter{slug: "marta_kellen", vitality: "dead"}}
      iex> {TalesForge.Characters.Cast.dead?(cast, "marta_kellen"), TalesForge.Characters.Cast.dead?(cast, "osric")}
      {true, false}
  """
  @spec dead?(t(), String.t()) :: boolean()
  def dead?(cast, id) when is_map(cast), do: match?(%GameCharacter{vitality: "dead"}, cast[id])

  @doc "The name of `id`, or `id` when the cast has no name for it."
  @spec name(t(), String.t()) :: String.t()
  def name(cast, id) do
    case cast[id] do
      %GameCharacter{name: name} when is_binary(name) -> name
      _ -> id
    end
  end

  @doc "The characters, ordered by slug."
  @spec sorted(t()) :: [GameCharacter.t()]
  def sorted(cast), do: cast |> Map.values() |> Enum.sort_by(& &1.slug)

  @doc """
  The slugs of the living characters at `location_id` that are not in
  `except` (the present NPCs), ordered: the people of a scene whom
  `present_npcs` does not list, such as a minor foe.

      iex> cast = %{
      ...>   "foe_thug" => %TalesForge.Characters.GameCharacter{slug: "foe_thug", location_id: "yard"},
      ...>   "foe_guard" => %TalesForge.Characters.GameCharacter{slug: "foe_guard", location_id: "yard", vitality: "dead"},
      ...>   "innkeep" => %TalesForge.Characters.GameCharacter{slug: "innkeep", location_id: "yard"}}
      iex> TalesForge.Characters.Cast.others_here(cast, "yard", ["innkeep"])
      ["foe_thug"]
  """
  @spec others_here(t(), String.t() | nil, [String.t()]) :: [String.t()]
  def others_here(cast, location_id, except) do
    for %GameCharacter{slug: slug, location_id: ^location_id, vitality: vitality} <- sorted(cast),
        vitality != "dead",
        slug not in except,
        do: slug
  end

  @doc """
  The gut reaction (the latest `{:feel, mood}` Intention) of each character
  that has one.

      iex> cast = %{"innkeep" => %TalesForge.Characters.GameCharacter{runtime: %{"reaction" => %{"emotion" => "wary"}}},
      ...>   "smith" => %TalesForge.Characters.GameCharacter{}}
      iex> TalesForge.Characters.Cast.reactions(cast)
      %{"innkeep" => %{"emotion" => "wary"}}
  """
  @spec reactions(t()) :: %{String.t() => map()}
  def reactions(cast) do
    for {id, %GameCharacter{runtime: %{"reaction" => %{} = reaction}}} <- cast,
        into: %{},
        do: {id, reaction}
  end

  @doc "The gut reaction of `id`, or nil."
  @spec reaction(t(), String.t()) :: map() | nil
  def reaction(cast, id), do: Map.get(reactions(Map.take(cast, [id])), id)

  @doc """
  The character as the intent context and the play page show it: id, name,
  role, disposition (its mood), OCEAN scores and Maslow level (for how hard
  it works to understand an unclear player, `TalesForge.Game.Intent.Clarify.patience/1`),
  concern priority, portrait and place.

      iex> TalesForge.Characters.Cast.details(%TalesForge.Characters.GameCharacter{slug: "innkeep", name: "Brenna Holt",
      ...>   role: "innkeeper", mood: "warm", location_id: "valley_inn",
      ...>   runtime: %{"current_concern" => %{"priority" => 6}}})
      %{"id" => "innkeep", "name" => "Brenna Holt", "role" => "innkeeper", "disposition" => "warm",
        "ocean" => %{}, "maslow" => nil, "concern_priority" => 6, "portrait_url" => nil, "location_id" => "valley_inn"}
  """
  @spec details(GameCharacter.t()) :: map()
  def details(%GameCharacter{} = gc) do
    %{
      "id" => gc.slug,
      "name" => gc.name || gc.slug,
      "role" => gc.role || "present",
      "disposition" => gc.mood || "neutral",
      "ocean" => gc.ocean,
      "maslow" => gc.maslow_level,
      "concern_priority" => concern_priority(gc.runtime["current_concern"]),
      "portrait_url" => gc.extra["portrait_url"],
      "location_id" => gc.location_id
    }
  end

  defp concern_priority(%{} = concern), do: Map.get(concern, "priority", 0)
  defp concern_priority(_concern), do: 0
end

defmodule TalesForge.Characters.Cast.FirstMeeting do
  @moduledoc """
  Marks each present NPC as a first meeting or as one who has met the
  character (board card 84e11f16).

  Fredrik's rule: there is no new memory system. When the NPC's memory does
  not hold the character's name, the NPC does not know them. The step reads
  only the memory that the server has:

    * the NPC's memories (`runtime_state["memories"]`, written by the
      engine, for example from fronts) that name the character (full or
      first name) or have a `"who"`. Secret memories and "Overheard ..."
      memories (in old sessions only) do not count: to hear
      someone in the room is not to meet them. With no character name, any
      other memory counts;
    * the NPC's dialogue lines (`world_state["npc_memory"]`,
      `TalesForge.Characters.Memory.Dialogue`);
    * a relationship score that is not 0 (the caller reads it from its
      fact, `TalesForge.Characters.Memory.Relationships.score/2`).

  Any of these means `:has_met`. Old sessions are not migrated: an NPC with
  no memory there is a first meeting.

  Pure: no Repo, no LLM.
  """

  @typedoc "The meeting status of one NPC."
  @type status :: :first_meeting | :has_met

  @doc """
  The status of an NPC from `{npc, score}` (the NPC, a
  `TalesForge.Characters.Person` or a map with its `runtime_state`, and its
  relationship score), its dialogue lines and the character's name.

      iex> alias TalesForge.Characters.Cast.FirstMeeting
      iex> npc = fn memories -> %{runtime_state: %{"memories" => memories}} end
      iex> FirstMeeting.status({npc.([]), 0.0}, [], "Ezzor")
      :first_meeting
      iex> FirstMeeting.status({npc.([%{"summary" => "Sold Ezzor rope."}]), 0.0}, [], "Ezzor")
      :has_met
      iex> FirstMeeting.status({npc.([%{"summary" => "Sold Tam rope."}]), 0.0}, [], "Ezzor")
      :first_meeting
      iex> FirstMeeting.status({npc.([%{"summary" => "Overheard player: Ezzor here."}]), 0.0}, [], "Ezzor")
      :first_meeting
      iex> FirstMeeting.status({npc.([]), 0.5}, [], "Ezzor")
      :has_met
      iex> FirstMeeting.status({npc.([]), 0.0}, ["Two silver, no less."], "Ezzor")
      :has_met
      iex> FirstMeeting.status({npc.([%{"summary" => "x", "secret" => true}]), 0.0}, nil, nil)
      :first_meeting
  """
  @spec status({map(), number()}, [String.t()] | nil, String.t() | nil) :: status()
  def status({%{runtime_state: runtime_state}, score}, dialogue_lines, character_name) do
    runtime = runtime_state || %{}

    if memories?(runtime["memories"], names(character_name)) or List.wrap(dialogue_lines) != [] or
         score != 0,
       do: :has_met,
       else: :first_meeting
  end

  defp memories?(memories, names),
    do: memories |> List.wrap() |> Enum.any?(&knows?(&1, names))

  defp knows?(%{"secret" => true}, _names), do: false

  defp knows?(%{} = memory, names) do
    text = to_string(memory["what"] || memory["summary"] || "")

    cond do
      String.starts_with?(text, "Overheard ") -> false
      Map.has_key?(memory, "who") -> true
      names == [] -> true
      true -> Enum.any?(names, &Regex.match?(~r/\b#{Regex.escape(&1)}\b/iu, text))
    end
  end

  defp knows?(_memory, _names), do: false

  defp names(name) when is_binary(name) and name != "" do
    name = String.trim(name)
    Enum.uniq([name, name |> String.split() |> hd()])
  end

  defp names(_name), do: []

  @doc """
  The status of each NPC, by id. `npcs` are `{npc, score}`: the NPC (a
  `TalesForge.Characters.Person` or a map with its `npc_id` and
  `runtime_state`) and its relationship score; `dialogue_memory` is
  `world_state["npc_memory"]`.

      iex> TalesForge.Characters.Cast.FirstMeeting.mark([{%{npc_id: "drover", runtime_state: %{}}, 0.0},
      ...>   {%{npc_id: "innkeep", runtime_state: %{}}, 1.0}], %{}, "Ezzor")
      %{"drover" => :first_meeting, "innkeep" => :has_met}
  """
  @spec mark([{map(), number()}], map() | nil, String.t() | nil) :: %{String.t() => status()}
  def mark(npcs, dialogue_memory, character_name) do
    Map.new(npcs, fn {%{npc_id: id}, _score} = npc ->
      {id, status(npc, Map.get(dialogue_memory || %{}, id), character_name)}
    end)
  end

  @doc """
  The GM rule for the present NPCs, or nil when no NPC meets the character
  for the first time and no NPC has hooks. `npcs` are `{name, status,
  hooks?}`.

      iex> TalesForge.Characters.Cast.FirstMeeting.rule([{"Brenna Holt", :has_met, false}])
      nil
      iex> TalesForge.Characters.Cast.FirstMeeting.rule([{"Mags Ferrow", :first_meeting, true}]) =~ "Mags Ferrow"
      true
  """
  @spec rule([{String.t(), status(), boolean()}]) :: String.t() | nil
  def rule(npcs) do
    first = for {name, :first_meeting, _} <- npcs, do: name
    hooks? = Enum.any?(npcs, fn {_, _, h} -> h end)

    lines =
      if(first != [],
        do: [
          "First meeting: #{Enum.join(first, ", ")} has never met the character. " <>
            "They do not know the character and have never talked with them. " <>
            ~s(No "back again", no "as I said", no "still thinking on" and no earlier offer. ) <>
            "They may know the character by rumour or reputation, but they do not speak as if they talked before."
        ],
        else: []
      ) ++
        if(hooks?,
          do: [
            "Hooks are things an NPC can offer or say now. They are not things the NPC said to the character before."
          ],
          else: []
        )

    if lines != [], do: Enum.join(["## Meeting the character" | lines], "\n")
  end
end
