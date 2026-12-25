defmodule TalesForge.AI.Prompt.Profile do
  @moduledoc """
  The single registry of prompt sections per call type (`TalesForge.AI.Prompt`).

  For the narration calls (`:gm` and `:scene`) the cache order is:

    1. static: the narrator voice, the adventure rules, the task;
    2. session: the character sheet and the opening scene;
    3. turn: the per-turn state; for a GM turn also the server bounds, the
       validated player action and the handler result.

  The profile holds all the role checks. A section only
  renders its data. A section is in the profile or not; no flag adds one.
  The production role gets the lean GM task (`gm_task_fragments/1`);
  its lean reply (no `location_name`) is the `:lean`
  variant of `TalesForge.AI.LLM.gm_variant/1`.
  """

  alias TalesForge.AI.Prompt.Ctx
  alias TalesForge.AI.Prompt.Sections

  @doc "The static sections (system messages)."
  @spec static_sections(Ctx.t()) :: [module()]
  def static_sections(%Ctx{call: call}) when call in [:gm, :scene],
    do: [Sections.Narrator, Sections.Rules, Sections.Task]

  @doc "The session sections."
  @spec session_sections(Ctx.t()) :: [module()]
  def session_sections(%Ctx{call: call}) when call in [:gm, :scene],
    do: [Sections.CharacterSheet, Sections.Opening]

  @doc "The turn sections."
  @spec turn_sections(Ctx.t()) :: [module()]
  def turn_sections(%Ctx{call: :scene}), do: state_sections()
  def turn_sections(%Ctx{call: :gm}), do: state_sections() ++ [Sections.GmTurnAction]

  @doc "All sections for `ctx`, in cache order."
  @spec sections(Ctx.t()) :: [module()]
  def sections(ctx), do: static_sections(ctx) ++ session_sections(ctx) ++ turn_sections(ctx)

  @doc "The section ids for `ctx`, in prompt order."
  @spec ids(Ctx.t()) :: [atom()]
  def ids(ctx), do: Enum.map(sections(ctx), & &1.id())

  defp state_sections do
    [
      Sections.PerceivedFacts,
      Sections.IntentContext,
      Sections.Characters,
      Sections.RecentTurns,
      Sections.SceneNow,
      Sections.Memories,
      Sections.Clues,
      Sections.Surroundings,
      Sections.Premise,
      Sections.Combat,
      Sections.Fallen,
      Sections.RestGrowth,
      Sections.PlayerRequest,
      Sections.Leave,
      Sections.FirstImpression,
      Sections.WisTells,
      Sections.Interjection,
      Sections.StateFacts
    ]
  end
end
