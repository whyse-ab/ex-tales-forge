defmodule Mix.Tasks.Health.Check.Renames do
  @moduledoc """
  Module renames that the health ratchet (`Mix.Tasks.Health.Check`) follows.

  The ratchet keys function debt (complexity, parameters, missing `@spec` or
  `@doc`) by module name. A module that moves to a new name would count as
  new debt. Each pair below is `{old module, new module}`. The base's debt
  under the old name is read as debt under the new name. A nested module
  follows its parent. The longest matching old name wins.

  `mix areas.check` reads the base's allowlist under the new names too, so
  a renamed module is not a new allowlist entry (issue 896).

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
    {"TalesForge.IntentJev.Read", "TalesForge.AI.Jev.Intent.Read"},
    {"TalesForge.IntentJev.Switch", "TalesForge.AI.Jev.Switch"},
    {"TalesForge.Game.JevIntent", "TalesForge.AI.Jev.Intent.Read"},
    {"TalesForge.Game.JevWindow", "TalesForge.AI.Jev.Window"},
    {"TalesForge.Game.JevSelfCheck", "TalesForge.AI.Jev.SelfCheck"},
    {"TalesForge.LLM", "TalesForge.AI.LLM"},
    {"TalesForge.Prompt", "TalesForge.AI.Prompt"},
    {"TalesForge.Game.Prompts", "TalesForge.AI.Prompt.Files"},
    {"TalesForge.CharacterCreation", "TalesForge.Characters.Creation"},
    {"TalesForge.CharacterDrafts", "TalesForge.Characters.Drafts"},
    {"TalesForge.Game.Perception", "TalesForge.World.Perception.Vision"},
    {"TalesForge.Social", "TalesForge.World.Perception"},
    {"TalesForge.Ops.Deploy.CodeHeat", "TalesForge.Ops.Maintenance.CodeHeat"},
    {"TalesForge.Game.Fronts", "TalesForge.World.Fronts.Play"},
    {"TalesForge.Game.WorldSim", "TalesForge.World.Tick"},
    {"TalesForge.Game.WorldClock", "TalesForge.World.Clock"},
    {"TalesForge.Game.Features", "TalesForge.World.Features"},
    {"TalesForge.Game.Pack", "TalesForge.World.Pack"},
    {"TalesForge.Game.Adventures", "TalesForge.World.Adventures"},
    {"TalesForge.Game.Prologue", "TalesForge.World.Adventures.Prologue"},
    {"TalesForge.Game.WorldCanon", "TalesForge.World.Adventures.Canon"},
    {"TalesForge.Game.World", "TalesForge.World.Crossroads"},
    {"TalesForge.Schemas.FrontInstance", "TalesForge.World.Schemas.FrontInstance"},
    {"TalesForge.Schemas.Scene", "TalesForge.World.Schemas.Scene"},
    {"TalesForge.Game.Cast", "TalesForge.Characters.Cast"},
    {"TalesForge.Game.FirstMeeting", "TalesForge.Characters.Cast.FirstMeeting"},
    {"TalesForge.Game.CharacterReactions", "TalesForge.Characters.Reactions"},
    {"TalesForge.Game.DialogueMemory", "TalesForge.Characters.Memory.Dialogue"},
    {"TalesForge.Game.Goods", "TalesForge.Items.Goods"},
    {"TalesForge.Game.ItemWords", "TalesForge.Items.Goods.Words"},
    {"TalesForge.Items.Goods.Words", "TalesForge.Items.Words"},
    {"TalesForge.GameDebug", "TalesForge.Ops.Admin.Debug"},
    {"TalesForge.AdminAuth", "TalesForge.Accounts.AdminAuth"},
    {"TalesForge.BearerToken", "TalesForge.Accounts.BearerToken"},
    {"TalesForge.PlayerAuth", "TalesForge.Accounts.PlayerAuth"},
    {"TalesForge.Players", "TalesForge.Accounts.Players"},
    {"TalesForge.ReviewerAuth", "TalesForge.Accounts.ReviewerAuth"},
    {"TalesForge.Config", "TalesForge.Ops.Config"},
    {"TalesForge.AppRole", "TalesForge.Ops.Admin.AppRole"},
    {"TalesForge.Costs", "TalesForge.Ops.Admin.Costs"},
    {"TalesForge.Online", "TalesForge.Ops.Admin.Online"},
    {"TalesForge.ProductApi", "TalesForge.Ops.Admin.ProductApi"},
    {"TalesForge.WorkflowClient", "TalesForge.Ops.WorkflowClient"},
    {"TalesForge.Coerce", "TalesForge.Game.Rules.Coerce"},
    {"TalesForge.Markdown", "TalesForgeWeb.Markdown"},
    {"TalesForge.Tales", "TalesForge.Game.Tales"},
    {"TalesForge.Characters.Levers", "TalesForge.Characters.Psyche"},
    {"TalesForge.Characters.Rows", "TalesForge.Characters.People"},
    {"TalesForge.Characters.Signals", "TalesForge.Characters.Intentions"},
    {"TalesForge.Characters.Agency", "TalesForge.Characters.Initiative"},
    {"TalesForge.Turn", "TalesForge.Game"},
    {"TalesForge.Game.Run", "TalesForge.Game.Turn.State"},
    {"TalesForge.Game.Structs", "TalesForge.Game.Actions"},
    {"TalesForge.Game.Structs.GMStructuredResponse", "TalesForge.Game.Actions.GMReply"},
    {"TalesForge.Game.Structs.HandlerResult", "TalesForge.Game.Actions.ActionResult"},
    {"TalesForge.Game.Board", "TalesForge.Game.Resolution"},
    {"TalesForge.Game.ActionHandler", "TalesForge.Game.Rules.Actions"},
    {"TalesForge.Game.ActionHandler.HandlerSpec", "TalesForge.Game.Rules.Actions.Spec"},
    {"TalesForge.Game.Adapters", "TalesForge.Game.Effects"},
    {"TalesForge.Game.Store", "TalesForge.Game.Records.Persist"},
    {"TalesForge.Game.Processor", "TalesForge.Game.Turn"},
    {"TalesForge.Game.Processor.Scene", "TalesForge.Game.Processor.Scene"},
    {"TalesForge.Game.Intentions", "TalesForge.Game.Intention.Apply"},
    {"TalesForge.Game.Intent.Clarification", "TalesForge.Game.Intent.Clarify"},
    {"TalesForge.Game.Mechanics", "TalesForge.Game.Rolls"},
    {"TalesForge.World.Agent", "TalesForge.World.Entity"},
    {"TalesForge.World.Sim", "TalesForge.World.Tick"},
    {"TalesForge.AI.Jev.Read", "TalesForge.AI.Jev.Intent.Read"},
    {"TalesForge.AI.Jev.Reading", "TalesForge.AI.Jev.Intent.Read"},
    {"TalesForge.Ops.Playtest.JevScoring", "TalesForge.Ops.Playtest.JevScorer"},
    {"TalesForge.World.Canon.Ruling", "TalesForge.World.Canon.Decision.Ruling"},
    {"TalesForge.Game.Ledger", "TalesForge.Game.Chronicle"},
    {"TalesForge.Game.Ledger.Allowed", "TalesForge.Game.Chronicle.Allowed"},
    {"TalesForge.Game.Ledger.Ask", "TalesForge.Game.Chronicle.Ask"},
    {"TalesForge.Game.Ledger.Ask.Turn", "TalesForge.Game.Chronicle.Ask.Turn"},
    {"TalesForge.Game.Ledger.Cast", "TalesForge.Game.Chronicle.Cast"},
    {"TalesForge.Game.Ledger.Commands", "TalesForge.Game.Chronicle.Commands"},
    {"TalesForge.Game.Ledger.Commands.Checks", "TalesForge.Game.Chronicle.Commands.Checks"},
    {"TalesForge.Game.Ledger.Commands.Go", "TalesForge.Game.Chronicle.Commands.Go"},
    {"TalesForge.Game.Ledger.Commands.Grammar", "TalesForge.Game.Chronicle.Commands.Grammar"},
    {"TalesForge.Game.Ledger.Facts", "TalesForge.Game.Chronicle.Facts"},
    {"TalesForge.Game.Ledger.Hooks", "TalesForge.Game.Chronicle.Hooks"},
    {"TalesForge.Game.Ledger.Hooks.View", "TalesForge.Game.Chronicle.Hooks.View"},
    {"TalesForge.Game.Ledger.Layers", "TalesForge.Game.Chronicle.Layers"},
    {"TalesForge.Game.Ledger.Layers.Hooks", "TalesForge.Game.Chronicle.Layers.Hooks"},
    {"TalesForge.Game.Ledger.Layers.Places", "TalesForge.Game.Chronicle.Layers.Places"},
    {"TalesForge.Game.Ledger.Layers.Stack", "TalesForge.Game.Chronicle.Layers.Stack"},
    {"TalesForge.Game.Ledger.Move", "TalesForge.Game.Chronicle.Move"},
    {"TalesForge.Game.Ledger.NpcLead", "TalesForge.Game.Chronicle.Lead"},
    {"TalesForge.Game.Ledger.NpcOffer", "TalesForge.Game.Chronicle.NpcOffer"},
    {"TalesForge.Game.Ledger.NpcOffer.Line", "TalesForge.Game.Chronicle.NpcOffer.Line"},
    {"TalesForge.Game.Ledger.Offers", "TalesForge.Game.Chronicle.Offers"},
    {"TalesForge.Game.Ledger.Places", "TalesForge.Game.Chronicle.Places"},
    {"TalesForge.Game.Ledger.Session", "TalesForge.Game.Chronicle.Session"},
    {"TalesForge.Game.Ledger.Start", "TalesForge.Game.Chronicle.Start"},
    {"TalesForge.Game.Ledger.Start.Hooks", "TalesForge.Game.Chronicle.Start.Hooks"},
    {"TalesForge.Game.Ledger.Start.Places", "TalesForge.Game.Chronicle.Start.Places"},
    {"TalesForge.Game.Ledger.Talk", "TalesForge.Game.Chronicle.Talk"},
    {"TalesForge.Game.Ledger.Talk.Adapter", "TalesForge.Game.Chronicle.Talk.Adapter"},
    {"TalesForge.Game.Ledger.Talk.Models", "TalesForge.Game.Chronicle.Talk.Models"},
    {"TalesForge.Game.Ledger.Talk.Npc", "TalesForge.Game.Chronicle.Talk.Npc"},
    {"TalesForge.Game.Ledger.Talk.Question", "TalesForge.Game.Chronicle.Talk.Question"},
    {"TalesForge.Game.NpcActor", "TalesForge.Game.CharacterVoice"},
    {"TalesForge.Characters.NpcIntentions", "TalesForge.Characters.Intentions"},
    {"TalesForge.Characters.Roster.NpcBlock", "TalesForge.Characters.Roster.Block"},
    {"TalesForge.Game.Chronicle.NpcLead", "TalesForge.Game.Chronicle.Lead"}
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
    mod = path |> Enum.join(".") |> rename_module(renames)
    Enum.join([mod, hd(fun)], ".") <> Enum.map_join(arity, &("/" <> &1))
  end

  @doc "The list: `{old module, new module}` pairs."
  @spec renames() :: [{String.t(), String.t()}]
  def renames, do: @renames

  @doc """
  Renames a module name as in the list. `mix areas.check` uses it to read
  the base's allowlist under the new names.

      iex> alias Mix.Tasks.Health.Check.Renames
      iex> Renames.rename_module("A.B", [{"A", "X"}])
      "X.B"
  """
  @spec rename_module(String.t(), [{String.t(), String.t()}]) :: String.t()
  def rename_module(mod, renames) do
    swap(mod, renames |> Enum.filter(&matches?(mod, elem(&1, 0))) |> longest())
  end

  defp matches?(mod, old), do: mod == old or String.starts_with?(mod, old <> ".")
  defp longest(found), do: Enum.max_by(found, &String.length(elem(&1, 0)), fn -> nil end)
  defp swap(mod, nil), do: mod
  defp swap(mod, {old, new}), do: new <> String.replace_prefix(mod, old, "")
end
