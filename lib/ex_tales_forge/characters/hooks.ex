defmodule TalesForge.Characters.Hooks do
  @moduledoc """
  The hooks of an NPC as the GM prompt sees them (#899, decision 0031).

  A pack hook is `%{"id" => id, "names" => [key name], "text" => text}`. The
  prompt shows only the text of the hooks the NPC has not told the player
  character yet. `told` is a set of `{npc_character_id, hook_id}`
  (`TalesForge.Game.HooksTold.told/1`). A plain-text hook of a row seeded
  before #899 is always shown.
  """

  alias TalesForge.Characters.Person

  @doc """
  The NPC `inst` with only the text of its untold hooks.

      iex> inst = %TalesForge.Characters.Person{row: %{id: "n1"},
      ...>   personality: %{"hooks" => [%{"id" => "osric_job", "text" => "Osric pays."},
      ...>     %{"id" => "caldern", "text" => "Caldern drinks."}, "An old hook."]}}
      iex> TalesForge.Characters.Hooks.untold(inst, MapSet.new([{"n1", "osric_job"}])).personality["hooks"]
      ["Caldern drinks.", "An old hook."]
  """
  @spec untold(Person.t(), MapSet.t() | nil) :: Person.t()
  def untold(%Person{row: %{id: npc}, personality: definition} = inst, told) do
    hooks =
      for hook <- List.wrap(definition["hooks"]),
          not told?(hook, npc, told || MapSet.new()),
          do: text(hook)

    %{inst | personality: Map.put(definition, "hooks", hooks)}
  end

  defp told?(%{"id" => id}, npc, told), do: MapSet.member?(told, {npc, id})
  defp told?(_text, _npc, _told), do: false

  defp text(%{"text" => text}), do: text
  defp text(text), do: text
end
