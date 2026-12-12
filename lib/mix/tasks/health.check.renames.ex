defmodule Mix.Tasks.Health.Check.Renames do
  @moduledoc """
  Module renames that the health ratchet (`Mix.Tasks.Health.Check`) follows.

  The ratchet keys function debt (complexity, parameters, missing `@spec` or
  `@doc`) by module name. A module that moves to a new name would count as
  new debt. Each pair below is `{old module, new module}`. The base's debt
  under the old name is read as debt under the new name. A nested module
  follows its parent. The longest matching old name wins.

  The list is temporary (decision 0013, issue 861). Remove an entry, or the
  whole list, when the AI area follow-ups have paid down the debt under the
  new names.
  """

  @renames [
    {"TalesForge.AICalls", "TalesForge.AI.Calls"},
    {"TalesForge.GMReasoning", "TalesForge.AI.GMReasoning"},
    {"TalesForge.IntentJev", "TalesForge.AI.Jev.Intent"},
    {"TalesForge.IntentJev.Breaker", "TalesForge.AI.Jev.Breaker"},
    {"TalesForge.IntentJev.Exchanges", "TalesForge.AI.Jev.Exchanges"},
    {"TalesForge.IntentJev.Failure", "TalesForge.AI.Jev.Failure"},
    {"TalesForge.IntentJev.Gate", "TalesForge.AI.Jev.Gate"},
    {"TalesForge.IntentJev.Path", "TalesForge.AI.Jev.Path"},
    {"TalesForge.IntentJev.Read", "TalesForge.AI.Jev.Read"},
    {"TalesForge.IntentJev.Switch", "TalesForge.AI.Jev.Switch"},
    {"TalesForge.Game.JevIntent", "TalesForge.AI.Jev.Reading"},
    {"TalesForge.Game.JevWindow", "TalesForge.AI.Jev.Window"},
    {"TalesForge.Game.JevSelfCheck", "TalesForge.AI.Jev.SelfCheck"},
    {"TalesForge.LLM", "TalesForge.AI.LLM"},
    {"TalesForge.Prompt", "TalesForge.AI.Prompt"},
    {"TalesForge.Game.Prompts", "TalesForge.AI.Prompt.Files"},
    {"TalesForge.CharacterCreation", "TalesForge.Characters.Creation"},
    {"TalesForge.CharacterDrafts", "TalesForge.Characters.Drafts"},
    {"TalesForge.GameCharacter", "TalesForge.Characters.GameCharacter"},
    {"TalesForge.GameCharacter.Actions", "TalesForge.Characters.Actions"},
    {"TalesForge.GameCharacter.Agency", "TalesForge.Characters.Agency"},
    {"TalesForge.GameCharacter.Attrs", "TalesForge.Characters.Attrs"},
    {"TalesForge.GameCharacter.Bookmarks", "TalesForge.Characters.Bookmarks"},
    {"TalesForge.GameCharacter.Class", "TalesForge.Characters.Class"},
    {"TalesForge.GameCharacter.Defaults", "TalesForge.Characters.Defaults"},
    {"TalesForge.GameCharacter.Initiative", "TalesForge.Characters.Initiative"},
    {"TalesForge.GameCharacter.Levers", "TalesForge.Characters.Levers"},
    {"TalesForge.GameCharacter.Moment", "TalesForge.Characters.Moment"},
    {"TalesForge.GameCharacter.PackRules", "TalesForge.Characters.PackRules"},
    {"TalesForge.GameCharacter.Person", "TalesForge.Characters.Person"},
    {"TalesForge.GameCharacter.Roster", "TalesForge.Characters.Roster"},
    {"TalesForge.GameCharacter.Rows", "TalesForge.Characters.Rows"},
    {"TalesForge.GameCharacter.RulesCheck", "TalesForge.Characters.RulesCheck"},
    {"TalesForge.GameCharacter.Seed", "TalesForge.Characters.Seed"},
    {"TalesForge.GameCharacter.Seeding", "TalesForge.Characters.Seeding"},
    {"TalesForge.GameCharacter.Signals", "TalesForge.Characters.Signals"},
    {"TalesForge.GameCharacter.Store", "TalesForge.Characters.Store"},
    {"TalesForge.GameCharacter.Thought", "TalesForge.Characters.Thought"},
    {"TalesForge.GameCharacter.Compression", "TalesForge.Characters.Memory.Compression"},
    {"TalesForge.GameCharacter.Memories", "TalesForge.Characters.Memory.Rows"},
    {"TalesForge.GameCharacter.MemoryLog", "TalesForge.Characters.Memory.Log"},
    {"TalesForge.GameCharacter.Relationships", "TalesForge.Characters.Memory.Relationships"},
    {"TalesForge.Schemas.CharacterBookmark", "TalesForge.Characters.Bookmarks.Bookmark"},
    {"TalesForge.Schemas.CharacterMemory", "TalesForge.Characters.Memory.Entry"},
    {"TalesForge.Schemas.GameCharacter", "TalesForge.Characters.Schemas.GameCharacter"},
    {"TalesForge.Schemas.GameCharacter.Concern", "TalesForge.Characters.Schemas.Concern"},
    {"TalesForge.Schemas.GameCharacter.Ocean", "TalesForge.Characters.Schemas.Ocean"},
    {"TalesForge.Schemas.GameCharacter.Stats", "TalesForge.Characters.Schemas.Stats"},
    {"TalesForge.Schemas.GameCharacter.InventoryItem",
     "TalesForge.Schemas.GameCharacter.InventoryItem"},
    {"TalesForge.Game.Perception", "TalesForge.World.Perception.Vision"},
    {"TalesForge.Social", "TalesForge.World.Perception"}
  ]

  @doc "The base's function names, with modules renamed as in the list."
  @spec apply(map(), [{String.t(), String.t()}]) :: map()
  def apply(baseline, renames \\ @renames) do
    Map.new(baseline, fn
      {key, funs} when key in ["complex_functions", "wide_functions", "undocumented_functions"] ->
        {key, Enum.map(funs, &Map.update!(&1, "function", fn name -> rename(name, renames) end))}

      other ->
        other
    end)
  end

  @doc """
  Renames the module part of `"Mod.fun"` or `"Mod.fun/arity"`.

      iex> alias Mix.Tasks.Health.Check.Renames
      iex> Renames.rename("A.B.f/2", [{"A", "X"}])
      "X.B.f/2"
      iex> Renames.rename("AB.f", [{"A", "X"}])
      "AB.f"
  """
  @spec rename(String.t(), [{String.t(), String.t()}]) :: String.t()
  def rename(name, renames) do
    [mod_fun | arity] = String.split(name, "/", parts: 2)
    {path, fun} = mod_fun |> String.split(".") |> Enum.split(-1)
    mod = Enum.join(path, ".")
    renamed = renames |> Enum.filter(&matches?(mod, elem(&1, 0))) |> longest()
    Enum.join([swap(mod, renamed), hd(fun)], ".") <> Enum.map_join(arity, &("/" <> &1))
  end

  defp matches?(mod, old), do: mod == old or String.starts_with?(mod, old <> ".")
  defp longest(found), do: Enum.max_by(found, &String.length(elem(&1, 0)), fn -> nil end)
  defp swap(mod, nil), do: mod
  defp swap(mod, {old, new}), do: new <> String.replace_prefix(mod, old, "")
end
