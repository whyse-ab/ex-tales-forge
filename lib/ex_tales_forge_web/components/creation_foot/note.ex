defmodule TalesForgeWeb.CreationFoot.Note do
  @moduledoc """
  The words of "Begin the tale" in `TalesForgeWeb.CreationFoot`: the button's
  label and the note under it. The note says what is still needed, then, while
  the GM fills the blank text parts, that it is doing so, and after
  (`TalesForgeWeb.CreationLive.FillOnBegin`) what it did: the parts it wrote,
  or that it could not and the page shows the defaults. While the sex is
  missing the note points at the Male and Female chips under Sex.
  """
  alias TalesForge.CharacterCreation.Parts

  @needed [
    {"name", "a name"},
    {"sex", "a sex"},
    {"people", "a people"},
    {"class", "a calling"},
    {"origin", "a past"}
  ]

  @filled %{
    "look" => "look",
    "carry" => "how they carry themselves",
    "paragraph" => "story"
  }

  @doc "The button's label: waiting for the GM's answer, filling, or plain."
  @spec label(boolean(), map() | nil) :: String.t()
  def label(true, _fill), do: "Beginning after the GM's answer…"
  def label(false, %{}), do: "Filling in the blanks…"
  def label(false, nil), do: "Begin the tale"

  @doc "The note under the button for the `fill` in flight and the `fill_note` of the last fill."
  @spec text(map(), map() | nil, term()) :: String.t()
  def text(_parts, %{}, _note), do: "The GM is filling in what is still blank…"

  def text(_parts, nil, {:filled, keys}) do
    "The GM filled in the #{keys |> Enum.map(&@filled[&1]) |> words()}, marked as its " <>
      "suggestions. Change or clear any of them, then begin."
  end

  def text(_parts, nil, :failed) do
    "The GM could not fill in the blanks, so the page shows the defaults. " <>
      "Write them yourself, or begin as it is."
  end

  def text(parts, nil, _note) do
    case for({key, words} <- @needed, Parts.value(parts, key) == nil, do: words) do
      [] -> "Only this ends it. You can keep talking for as long as you like."
      missing -> "Still needed: #{words(missing)}.#{chips(parts)}"
    end
  end

  defp chips(parts) do
    if Parts.value(parts, "sex") == nil, do: " Choose Male or Female under Sex.", else: ""
  end

  defp words([one]), do: one
  defp words(many), do: "#{Enum.join(Enum.drop(many, -1), ", ")} and #{List.last(many)}"
end
