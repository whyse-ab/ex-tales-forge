defmodule TalesForge.CharacterCreation.Fill.LLMAdapter do
  @moduledoc """
  The live fill (`TalesForge.CharacterCreation.Fill.Adapter`): one call of
  `TalesForge.LLM.complete_creation_fill/3`, purpose `creation_fill`, with the
  messages of `TalesForge.CharacterCreation.Fill.Prompt` and the schema of the
  blank parts. The call gives up after `TalesForge.CharacterCreation.Fill.timeout_ms/0`
  and is not retried. With no model configured (mock) it answers like
  `TalesForge.CharacterCreation.Fill.StubAdapter`.
  """
  @behaviour TalesForge.CharacterCreation.Fill.Adapter

  alias TalesForge.CharacterCreation.Fill
  alias TalesForge.CharacterCreation.Fill.{Prompt, StubAdapter}
  alias TalesForge.LLM

  @impl true
  def fill(request, opts) do
    result =
      LLM.complete_creation_fill(Prompt.messages(request), Fill.schema(request.blanks),
        draft_id: opts[:draft_id],
        receive_timeout: Fill.timeout_ms()
      )

    case result do
      {:error, :mock_model} -> StubAdapter.fill(request, opts)
      result -> result
    end
  end
end
