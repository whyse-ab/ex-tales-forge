defmodule TalesForge.CharacterCreation.Fill.StubAdapter do
  @moduledoc """
  A fill that writes nothing, no model: the live adapter
  (`TalesForge.CharacterCreation.Fill.LLMAdapter`) answers like this when no
  model is configured, and tests use it unless they script a reply. Begin
  then goes ahead at once with the parts as they are.
  """
  @behaviour TalesForge.CharacterCreation.Fill.Adapter

  @impl true
  def fill(_request, _opts), do: {:ok, %{}}
end
