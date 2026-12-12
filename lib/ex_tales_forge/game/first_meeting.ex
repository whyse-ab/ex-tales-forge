defmodule TalesForge.Game.FirstMeeting do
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
      `TalesForge.Game.DialogueMemory`);
    * a relationship score that is not 0 (the caller reads it from its
      fact, `TalesForge.GameCharacter.Relationships.score/2`).

  Any of these means `:has_met`. Old sessions are not migrated: an NPC with
  no memory there is a first meeting.

  Pure: no Repo, no LLM.
  """

  @typedoc "The meeting status of one NPC."
  @type status :: :first_meeting | :has_met

  @doc """
  The status of an NPC from `{npc, score}` (the NPC, a
  `TalesForge.GameCharacter.Person` or a map with its `runtime_state`, and
  its relationship score), its dialogue lines and the character's name.

      iex> alias TalesForge.Game.FirstMeeting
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
  The status of each NPC, by id. `npcs` are `{npc, score}`: the NPC
  (a `TalesForge.GameCharacter.Person` or a map with its `npc_id` and
  `runtime_state`) and its relationship score; `dialogue_memory` is
  `world_state["npc_memory"]`.

      iex> TalesForge.Game.FirstMeeting.mark([{%{npc_id: "drover", runtime_state: %{}}, 0.0},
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

      iex> TalesForge.Game.FirstMeeting.rule([{"Brenna Holt", :has_met, false}])
      nil
      iex> TalesForge.Game.FirstMeeting.rule([{"Mags Ferrow", :first_meeting, true}]) =~ "Mags Ferrow"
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
