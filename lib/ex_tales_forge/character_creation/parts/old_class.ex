defmodule TalesForge.CharacterCreation.Parts.OldClass do
  @moduledoc """
  A draft stored with an old class id (`"wizard"`, `"cleric"`, `"druid"`)
  brought up to the new one (`TalesForge.GameCharacter.Class.upgrade/1`, no
  migration), in the draft's class and in its class part. Who set the part
  does not change.
  """

  alias TalesForge.GameCharacter.Class

  @doc "`draft` with its class and class part renamed."
  @spec upgrade(map()) :: map()
  def upgrade(%{class: class, parts: %{"class" => %{value: value} = part} = parts} = draft),
    do: %{
      draft
      | class: Class.upgrade(class),
        parts: %{parts | "class" => %{part | value: Class.upgrade(value)}}
    }

  def upgrade(%{class: class} = draft), do: %{draft | class: Class.upgrade(class)}
end
