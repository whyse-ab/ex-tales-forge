defmodule TalesForge.Characters.Creation.Read do
  @moduledoc """
  The typed read of the player's line, before the GM speaks
  (`docs/character-creation-v2-tech-note.md`): what the line itself sets, as
  player writes for `TalesForge.Characters.Creation.Parts`.

  * `aliases/2` is exact and free (`Read.Aliases`, `Sex.Line.read/1`), so the
    page can change the moment the line is sent.
  * `jev/2` asks Jev (`Read.Jev`) only for the people, class and origin that
    are still missing, inside the GM's background task, before the GM call.

  The nearest canon entry drives the numbers; the player's words are kept
  beside it.
  """

  alias TalesForge.Characters.Creation.{Parts, Sex}
  alias TalesForge.Characters.Creation.Read.{Aliases, Jev}

  @doc "The writes the aliases find in `line`, and the sex the line says of the player (`Sex.Line.read/1`)."
  @spec aliases(String.t(), TalesForge.World.Adventures.Canon.t()) :: [Parts.write()]
  def aliases(line, canon), do: Aliases.read(line, canon) ++ Sex.Line.read(line)

  @doc "The writes Jev reads in the ask's line for its `missing` kinds (`Read.Jev.read/2`)."
  defdelegate jev(ask, opts), to: Jev, as: :read
end
