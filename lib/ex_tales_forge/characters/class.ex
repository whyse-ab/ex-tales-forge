defmodule TalesForge.Characters.Class do
  @moduledoc """
  The class ids renamed on 2026-12-05 (`docs/decisions.md`): `cleric` is now
  `priest`, `wizard` is now `scholar` and `druid` is now `herbalist`.

  A stored character or draft keeps its old id until its next save. Each read
  edge calls `upgrade/1` (`TalesForge.Characters.GameCharacter.from_schema/1`,
  `TalesForge.Characters.Creation.Parts.Stored.upgrade/1`,
  `TalesForge.Characters.Creation.choose_class/2`), so the rules and the derive
  see only the new ids. There is no database rewrite.

  `words/0` gives the old names as words a player may still use for a class
  (`TalesForge.Characters.Creation.Read.Aliases`).
  """

  @renamed %{"cleric" => "priest", "wizard" => "scholar", "druid" => "herbalist"}
  @words %{"scholar" => ["wizard", "mage"], "priest" => ["cleric"], "herbalist" => ["druid"]}

  @doc """
  The current id of a stored class id. A new or unknown id stays as it is.

      iex> alias TalesForge.Characters.Class
      iex> Enum.map(["wizard", "cleric", "druid", "scholar", "ranger", nil], &Class.upgrade/1)
      ["scholar", "priest", "herbalist", "scholar", "ranger", nil]
  """
  @spec upgrade(String.t() | nil) :: String.t() | nil
  def upgrade(class), do: Map.get(@renamed, class, class)

  @doc "The other words for each renamed class, by its current id."
  @spec words() :: %{String.t() => [String.t()]}
  def words, do: @words
end
