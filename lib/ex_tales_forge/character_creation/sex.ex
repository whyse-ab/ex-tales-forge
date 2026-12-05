defmodule TalesForge.CharacterCreation.Sex do
  @moduledoc """
  The Sex part of the creation page (`docs/decisions.md`, 2026-12-05): the
  character is male or female, and nothing else is kept. A player can still
  look and play however they like; this only picks the "he" or "she" the text
  uses.

  * The part is **required to begin** (`TalesForge.CharacterCreation.Parts.ready?/1`).
    Only the player sets it: a self-description in a line
    (`TalesForge.CharacterCreation.Sex.Line`) or the Male and Female chips and
    the edit on the page (`TalesForge.CharacterCreation.Edit`). The GM and the
    fill on Begin never pick it.
  * `map/1` is the one mapper from a stored value to a sex. The old pronoun
    chips become `"male"` (he/him) and `"female"` (she/her); anything else
    (they/them, the player's own words) is not set. It is used for old drafts
    (`upgrade/1`, no migration) and for old characters (`of_definition/1`,
    read only: a character that maps to unset keeps playing, and the GM uses
    their name).
  * The heading of "How he/she carries …" follows the part (`heading/1`).
  """

  @sexes ["male", "female"]
  @old %{"he/him" => "male", "she/her" => "female"}

  @doc "The two sexes, in page order."
  @spec all() :: [String.t()]
  def all, do: @sexes

  @doc "The chip or option text for `sex`."
  @spec label(String.t() | nil) :: String.t() | nil
  def label(nil), do: nil
  def label(sex), do: String.capitalize(sex)

  @doc """
  The sex a stored value stands for, or `nil`: the one mapper for drafts and
  characters.

      iex> alias TalesForge.CharacterCreation.Sex
      iex> {Sex.map("he/him"), Sex.map("She/Her"), Sex.map("male")}
      {"male", "female", "male"}
      iex> {Sex.map("they/them"), Sex.map("xe/xem"), Sex.map(nil)}
      {nil, nil, nil}
  """
  @spec map(term()) :: String.t() | nil
  def map(value) when is_binary(value) do
    key = value |> String.trim() |> String.downcase()
    if key in @sexes, do: key, else: @old[key]
  end

  def map(_value), do: nil

  @doc """
  The sex of a stored character `definition`: its `"sex"`, else its old
  `"pronouns"` through `map/1`, else `nil`. Nothing is rewritten.

      iex> alias TalesForge.CharacterCreation.Sex
      iex> {Sex.of_definition(%{"sex" => "female"}), Sex.of_definition(%{"pronouns" => "he/him"})}
      {"female", "male"}
      iex> Sex.of_definition(%{"pronouns" => "they/them", "name" => "Tam"})
      nil
  """
  @spec of_definition(map()) :: String.t() | nil
  def of_definition(%{"sex" => sex}), do: map(sex)
  def of_definition(%{"pronouns" => pronouns}), do: map(pronouns)
  def of_definition(_definition), do: nil

  @doc """
  A stored draft with its `"pronouns"` part, declined values and cleared mark
  turned into the sex part through `map/1`. A pronoun that maps to nothing is
  dropped, so the part is not set.
  """
  @spec upgrade(map()) :: map()
  def upgrade(%{parts: parts} = draft) do
    {old, rest} = Map.pop(parts, "pronouns")
    mapped = old && map(old.value)

    %{draft | parts: if(mapped, do: Map.put_new(rest, "sex", %{old | value: mapped}), else: rest)}
    |> Map.update(:declined, %{}, &Map.delete(&1 || %{}, "pronouns"))
    |> Map.update(:cleared, [], &List.delete(&1 || [], "pronouns"))
  end

  @doc "The heading of the carriage scales: follows the sex; unset reads as they."
  @spec heading(String.t() | nil) :: String.t()
  def heading("male"), do: "How he carries himself"
  def heading("female"), do: "How she carries herself"
  def heading(_other), do: "How they carry themselves"
end
