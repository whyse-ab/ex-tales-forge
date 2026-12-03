defmodule TalesForge.CharacterCreation.Read do
  @moduledoc """
  The typed read of the player's line, before the GM speaks
  (`docs/character-creation-v2-tech-note.md`): what the line itself sets, as
  player writes for `TalesForge.CharacterCreation.Parts`.

  * `aliases/2` is exact and free (`Read.Aliases`), so the slip can change the
    moment the line is sent.
  * `jev/2` asks Jev (`Read.Jev`) only for the people, class and origin that
    are still missing, inside the GM's background task, before the GM call.

  The nearest canon entry drives the numbers; the player's words are kept
  beside it.
  """

  alias TalesForge.CharacterCreation.Read.{Aliases, Jev}

  @doc "The writes the aliases find in `line`."
  defdelegate aliases(line, canon), to: Aliases, as: :read

  @doc "The writes Jev reads in the ask's line for its `missing` kinds (`Read.Jev.read/2`)."
  defdelegate jev(ask, opts), to: Jev, as: :read
end
