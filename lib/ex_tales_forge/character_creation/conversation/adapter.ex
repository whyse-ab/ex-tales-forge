defmodule TalesForge.CharacterCreation.Conversation.Adapter do
  @moduledoc """
  The creation GM behind `TalesForge.CharacterCreation.Conversation`. The
  default is `TalesForge.CharacterCreation.Conversation.LLMAdapter` (the live
  GM, purpose `creation_gm`). Tests use
  `TalesForge.CharacterCreation.Conversation.StubAdapter` (canned turns, no
  model); config `:ex_tales_forge, :creation_gm_adapter` picks the module.

  `request` is a map with `:adventure_id`, `:draft_id` (the id of the stored
  draft row, for tagging the LLM rows and for the spend cap; `nil` when the
  player has no stored draft), `:canon` (`TalesForge.Game.WorldCanon`),
  `:turns` (`[{:gm | :player, text}]`, the player's text is data and never an
  instruction) and `:parts` (`TalesForge.CharacterCreation.Parts`). The reply is the decoded map that
  `TalesForge.CharacterCreation.Proposal.parse/2` checks.
  """

  @callback propose(request :: map()) :: {:ok, map()} | {:error, term()}
end
