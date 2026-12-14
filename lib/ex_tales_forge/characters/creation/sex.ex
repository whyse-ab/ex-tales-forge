defmodule TalesForge.Characters.Creation.Sex do
  @moduledoc """
  The Sex part of the creation page (`docs/decisions.md`, 2026-12-05): the
  character is male or female, and nothing else is kept. A player can still
  look and play however they like; this only picks the "he" or "she" the text
  uses.

  * The part is **required to begin** (`TalesForge.Characters.Creation.Parts.ready?/1`).
    Only the player sets it: a self-description in a line
    (`TalesForge.Characters.Creation.Sex.Line`) or the Male and Female words and
    the edit on the page (`TalesForge.Characters.Creation.Edit`). The GM and the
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

  @doc "The word shown on the page for `sex`."
  @spec label(String.t() | nil) :: String.t() | nil
  def label(nil), do: nil
  def label(sex), do: String.capitalize(sex)

  @doc """
  The sex a stored value stands for, or `nil`: the one mapper for drafts and
  characters.

      iex> alias TalesForge.Characters.Creation.Sex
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

      iex> alias TalesForge.Characters.Creation.Sex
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
end

defmodule TalesForge.Characters.Creation.Sex.Heading do
  @moduledoc """
  The heading of the carriage scales on the creation page. Once the sex is
  set it uses the name ("How Gav carries himself" / "herself"), or "he" /
  "she" when there is no name yet. Before the sex is set it is "Bearing".
  Slick's proposal has no unset heading.
  """

  @doc """
  The heading for a sex and an optional name.

      iex> alias TalesForge.Characters.Creation.Sex.Heading
      iex> Heading.text("male", "Gav")
      "How Gav carries himself"
      iex> Heading.text("female", "Brin")
      "How Brin carries herself"
      iex> Heading.text(nil, "Gav")
      "Bearing"
  """
  @spec text(String.t() | nil, String.t() | nil) :: String.t()
  def text(sex, name \\ nil)
  def text("male", name), do: "How #{who(name, "he")} carries himself"
  def text("female", name), do: "How #{who(name, "she")} carries herself"
  def text(_other, _name), do: "Bearing"

  defp who(name, fallback) when is_binary(name) do
    case String.trim(name) do
      "" -> fallback
      trimmed -> trimmed
    end
  end

  defp who(_name, fallback), do: fallback
end

defmodule TalesForge.Characters.Creation.Sex.Line do
  @moduledoc """
  What the player's line says about their own sex
  (`TalesForge.Characters.Creation.Read.aliases/2`): only a self-description sets
  it. A bare "he" or "she" does not.

  A sentence sets it with a whole word for it ("a young man", "a woman", "I'm
  a boy") or with the chip phrase "he/him" or "she/her", unless the sentence is
  about someone else ("my brother is a man", "Brin's sister, she/her") or the
  word is negated ("not a man"). The first sentence that does wins. "They/them"
  and own words set nothing. The words that named it are kept.
  """

  alias TalesForge.Characters.Creation.Read.Aliases

  @male ~w(man male boy lad he/him)
  @word ~r/(?<![\p{L}-])(man|woman|male|female|boy|girl|lad|lass|he\/him|she\/her)(?![\p{L}-])/iu
  @kin ~w(brother sister sibling mother mom mum father dad parent son daughter child wife husband
          partner spouse friend cousin uncle aunt nephew niece grandmother grandfather mentor
          master apprentice rival ally companion lover king queen captain lord lady)
  @other Regex.compile!(
           "\\b(my|his|her|their|our|your|\\p{L}+['’]s)\\s+(#{Enum.join(@kin, "|")})s?\\b",
           "iu"
         )

  @doc """
  The write for the line's self-description, or none.

      iex> alias TalesForge.Characters.Creation.Sex.Line
      iex> Line.read("a fast talking young man, ex-thief")
      [{"sex", "male", "man"}]
      iex> Line.read("My name is Brin, she/her")
      [{"sex", "female", "she/her"}]
      iex> {Line.read("he is a dwarf"), Line.read("my brother is a man"), Line.read("They/them")}
      {[], [], []}
  """
  @spec read(String.t()) :: [{String.t(), String.t(), String.t()}]
  def read(line) do
    line
    |> String.split(~r/[.!?;\n]/u)
    |> Enum.reject(&Regex.match?(@other, &1))
    |> Enum.find_value([], &named/1)
  end

  defp named(sentence) do
    @word
    |> Regex.scan(sentence, return: :index, capture: :all_but_first)
    |> Enum.map(fn [{at, len}] ->
      {binary_part(sentence, 0, at), binary_part(sentence, at, len)}
    end)
    |> Enum.find_value(fn {before, words} ->
      if not Aliases.negated?(before), do: [{"sex", sex(words), words}]
    end)
  end

  defp sex(words), do: if(String.downcase(words) in @male, do: "male", else: "female")
end
