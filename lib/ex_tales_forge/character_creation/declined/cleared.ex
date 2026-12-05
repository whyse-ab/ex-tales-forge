defmodule TalesForge.CharacterCreation.Declined.Cleared do
  @moduledoc """
  The parts a player deliberately cleared (a blank save), kept on
  `Draft.cleared` so the fill on Begin does not write them back
  (`TalesForge.CharacterCreation.Fill`).
  """
  alias TalesForge.CharacterCreation.Draft
  alias TalesForge.CharacterCreation.Parts

  @doc "`draft` with any `:clear` in `writes` added to `Draft.cleared`."
  @spec note(Draft.t(), [Parts.write()]) :: Draft.t()
  def note(draft, writes) do
    keys =
      Enum.reduce(writes, draft.cleared || [], fn
        {key, :clear, _}, acc -> Enum.uniq(acc ++ [key])
        _write, acc -> acc
      end)

    %{draft | cleared: keys}
  end
end
