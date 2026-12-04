defmodule TalesForge.CharacterCreation.Begin.Character do
  @moduledoc """
  The character map `TalesForge.CharacterCreation.Begin` starts the tale
  with: the sheet `TalesForge.CharacterCreation.Derive` makes from the draft's
  parts (`TalesForge.CharacterCreation.LiveSheet.picks/1`), merged with what
  the page and the talk leave (`TalesForge.CharacterCreation.Story`).
  """

  alias TalesForge.CharacterCreation.{Derive, Draft, LiveSheet, Parts, Story}

  @doc "The character for `draft`, or `{:error, :not_ready}` before its parts are ready."
  @spec build(Draft.t()) :: {:ok, map()} | {:error, term()}
  def build(%{conversation: %{} = talk, parts: parts} = draft) do
    with true <- Parts.ready?(parts) || {:error, :not_ready},
         {:ok, sheet} <- Derive.character(draft.adventure_id, LiveSheet.picks(draft)) do
      {:ok, Map.merge(sheet, Story.build(parts, talk))}
    end
  end

  def build(_draft), do: {:error, :not_ready}
end
