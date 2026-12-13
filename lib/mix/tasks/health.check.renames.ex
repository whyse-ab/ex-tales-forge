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
    {"TalesForge.Game.Perception", "TalesForge.World.Perception.Vision"},
    {"TalesForge.Social", "TalesForge.World.Perception"},
    {"TalesForge.Ops.Deploy.CodeHeat", "TalesForge.Ops.Maintenance.CodeHeat"},
    {"TalesForge.Game.Fronts", "TalesForge.World.Fronts.Play"},
    {"TalesForge.Game.WorldSim", "TalesForge.World.Sim"},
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
    {"TalesForge.GameDebug", "TalesForge.Ops.Admin.Debug"},
    {"TalesForge.Game.Trade", "TalesForge.Turn.Trade.Trade"},
    {"TalesForge.Game.Offer", "TalesForge.Turn.Trade.Offer"},
    {"TalesForge.Game.CounterOffer", "TalesForge.Turn.Trade.CounterOffer"},
    {"TalesForge.Game.AskingPrice", "TalesForge.Turn.Trade.AskingPrice"},
    {"TalesForge.Game.NamedPrice", "TalesForge.Turn.Trade.NamedPrice"},
    {"TalesForge.Game.Bundle", "TalesForge.Turn.Trade.Bundle"},
    {"TalesForge.Game.Bargain", "TalesForge.Turn.Trade.Bargain"},
    {"TalesForge.Game.Inventory", "TalesForge.Turn.Trade.Inventory"},
    {"TalesForge.Game.Absent", "TalesForge.Turn.Trade.Absent"},
    {"TalesForge.Game.Mechanics", "TalesForge.Turn.Rules.Mechanics"},
    {"TalesForge.Game.DiceSystem", "TalesForge.Turn.Rules.DiceSystem"},
    {"TalesForge.Game.TargetCheck", "TalesForge.Turn.Rules.TargetCheck"},
    {"TalesForge.Game.Combat", "TalesForge.Turn.Rules.Combat"},
    {"TalesForge.Game.RollLine", "TalesForge.Turn.Rules.RollLine"},
    {"TalesForge.Game.SkillSplit", "TalesForge.Turn.Rules.SkillSplit"},
    {"TalesForge.Game.Progression", "TalesForge.Turn.Rules.Progression"},
    {"TalesForge.Game.Reflection", "TalesForge.Turn.Rules.Reflection"},
    {"TalesForge.Game.Train", "TalesForge.Turn.Rules.Train"},
    {"TalesForge.Game.Movement", "TalesForge.Turn.Rules.Movement"},
    {"TalesForge.Game.Travel", "TalesForge.Turn.Rules.Travel"},
    {"TalesForge.Game.Arrivals", "TalesForge.Turn.Rules.Arrivals"},
    {"TalesForge.Game.WalkThenTrade", "TalesForge.Turn.Rules.WalkThenTrade"},
    {"TalesForge.Game.Rest", "TalesForge.Turn.Rules.Rest"},
    {"TalesForge.Game.TurnRules", "TalesForge.Turn.Rules.TurnRules"},
    {"TalesForge.Game.Catalogue", "TalesForge.Turn.Rules.Catalogue"},
    {"TalesForge.Game.Economy", "TalesForge.Turn.Rules.Economy"},
    {"TalesForge.Game.Intent", "TalesForge.Turn.Intent"},
    {"TalesForge.Game.PlayerQuote", "TalesForge.Turn.Intent.PlayerQuote"},
    {"TalesForge.Game.Quoted", "TalesForge.Turn.Intent.Quoted"},
    {"TalesForge.Game.QuotedOrder", "TalesForge.Turn.Intent.QuotedOrder"},
    {"TalesForge.Game.Clarify", "TalesForge.Turn.Intent.Clarify"},
    {"TalesForge.Game.IntentClarification", "TalesForge.Turn.Intent.Clarification"},
    {"TalesForge.Game.IntentBands", "TalesForge.Turn.Intent.Bands"},
    {"TalesForge.Game.IntentCalibration", "TalesForge.Turn.Intent.Calibration"},
    {"TalesForge.Game.SelfCheck", "TalesForge.Turn.Checks.SelfCheck"},
    {"TalesForge.Game.Turn.SelfCheck", "TalesForge.Turn.Checks.SelfCheck.Step"},
    {"TalesForge.Game.StateFacts", "TalesForge.Turn.Checks.StateFacts"},
    {"TalesForge.Game.PremiseCheck", "TalesForge.Turn.Checks.PremiseCheck"},
    {"TalesForge.Game.Turn.Premise", "TalesForge.Turn.Checks.PremiseCheck.Step"},
    {"TalesForge.Game.ProseCheck", "TalesForge.Turn.Checks.ProseCheck"},
    {"TalesForge.Game.HistoryStrip", "TalesForge.Turn.Checks.HistoryStrip"},
    {"TalesForge.Game.Gestures", "TalesForge.Turn.Checks.Gestures"},
    {"TalesForge.Game.Turn", "TalesForge.Turn.Run"},
    {"TalesForge.Game.Turn.Board", "TalesForge.Turn.Board"},
    {"TalesForge.Game.Turn.Gm", "TalesForge.Turn.Gm"},
    {"TalesForge.Game.Turn.Adapters", "TalesForge.Turn.Adapters"},
    {"TalesForge.Game.Turn.Mechanics", "TalesForge.Turn.Mechanics"},
    {"TalesForge.Game.Turn.Combat", "TalesForge.Turn.Combat"},
    {"TalesForge.Game.Turn.Outcome", "TalesForge.Turn.Outcome"},
    {"TalesForge.Game.Turn.Reactions", "TalesForge.Turn.Reactions"},
    {"TalesForge.Game.Turn.Intentions", "TalesForge.Turn.Intentions"},
    {"TalesForge.Game.Turn.Place", "TalesForge.Turn.Place"},
    {"TalesForge.Game.Turn.NoPlace", "TalesForge.Turn.NoPlace"},
    {"TalesForge.Game.Turn.Walk", "TalesForge.Turn.Walk"},
    {"TalesForge.Game.Turn.NarratedArrival", "TalesForge.Turn.NarratedArrival"},
    {"TalesForge.Game.Turn.Store", "TalesForge.Turn.Store"},
    {"TalesForge.Game.Turn.Prompt", "TalesForge.Turn.Prompt"},
    {"TalesForge.Game.Turn.Notice", "TalesForge.Turn.Notice"},
    {"TalesForge.Game.Notice", "TalesForge.Turn.Notice.Detail"},
    {"TalesForge.Game.TurnProcessor", "TalesForge.Turn.Processor"},
    {"TalesForge.Game.SceneProcessor", "TalesForge.Turn.Processor.Scene"},
    {"TalesForge.Game.TurnApply", "TalesForge.Turn.Apply"},
    {"TalesForge.Game.ActionHandler", "TalesForge.Turn.ActionHandler"},
    {"TalesForge.Game.Context", "TalesForge.Turn.Context"},
    {"TalesForge.Game.Events", "TalesForge.Turn.Events"},
    {"TalesForge.Game.PlayPanel", "TalesForge.Turn.PlayPanel"},
    {"TalesForge.Game.OutcomeRecord", "TalesForge.Turn.OutcomeRecord"},
    {"TalesForge.Game.Schemas", "TalesForge.Turn.Structs"},
    {"TalesForge.Intention", "TalesForge.Turn.Intention"},
    {"TalesForge.GameSessions", "TalesForge.Turn.Sessions"},
    {"TalesForge.GameSessions.TurnRequest", "TalesForge.Turn.Sessions.Request"},
    {"TalesForge.PubSub.GameSession", "TalesForge.Turn.Sessions.PubSub"},
    {"TalesForge.TurnRecords", "TalesForge.Turn.Records"},
    {"TalesForge.World.Instance", "TalesForge.Turn.Instance"},
    {"TalesForge.World.TurnRequest", "TalesForge.Turn.Instance.Request"},
    {"TalesForge.Schemas.GameSession", "TalesForge.Turn.Schemas.GameSession"},
    {"TalesForge.Schemas.Turn", "TalesForge.Turn.Schemas.Turn"},
    {"TalesForge.Schemas.TurnRecord", "TalesForge.Turn.Schemas.TurnRecord"},
    {"TalesForge.Schemas.SessionEvent", "TalesForge.Turn.Schemas.SessionEvent"},
    {"TalesForge.Schemas.WorldState", "TalesForge.Turn.Schemas.WorldState"}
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
