defmodule TalesForge.AI.LLM.Prose do
  @moduledoc """
  The public door of the AI area for one plain prose call to the LLM client.
  The call-type rule: a read from free text to structured data is Jev
  (`TalesForge.AI.Jev`), and prose is the LLM. This module has no logic of
  its own.
  """

  @doc "One LLM call for plain prose (`TalesForge.AI.LLM.complete_prose/3`)."
  @spec complete(String.t(), String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  defdelegate complete(system, user, opts), to: TalesForge.AI.LLM, as: :complete_prose

  @spec complete_conversation(String.t(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, term()}
  def complete_conversation(system, user, opts) do
    complete(system, user, Keyword.put(opts, :tier, :conversation))
  end

  @spec complete_conversation_judge(String.t(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, term()}
  def complete_conversation_judge(system, user, opts) do
    complete(system, user, Keyword.put(opts, :tier, :conversation_judge))
  end
end
