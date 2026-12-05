defmodule TalesForge.CharacterCreation.Fill.Adapter do
  @moduledoc """
  The GM behind the fill on Begin (`TalesForge.CharacterCreation.Fill`). The
  default is `TalesForge.CharacterCreation.Fill.LLMAdapter` (purpose
  `creation_fill`); tests use `TalesForge.CharacterCreation.Fill.StubAdapter`.
  Config `:ex_tales_forge, :creation_fill_adapter` picks the module.

  `request` is `TalesForge.CharacterCreation.Fill.request/1`. `opts` has
  `:draft_id` (the stored row, for the ai_calls tag and the spend cap). The
  reply is the decoded map `TalesForge.CharacterCreation.Fill.write/2` reads,
  or an error: the caller keeps the defaults on any error.
  """

  @callback fill(request :: map(), opts :: keyword()) :: {:ok, map()} | {:error, term()}
end
