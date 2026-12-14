defmodule TalesForgeWeb.CreationFoot.Note do
  @moduledoc """
  The words around "Begin the tale": the button's label in the dock
  (`TalesForgeWeb.CreationFoot`), and what the checklist at the end of the
  page says (`TalesForgeWeb.CreationChecklist`). The checklist names the
  parts still needed for Begin, then, while the GM writes the
  blank text parts, that it is doing so, and after
  (`TalesForgeWeb.CreationLive.FillOnBegin`) what it did: the parts it wrote,
  or that it could not and the page shows the defaults.
  """
  alias TalesForge.Characters.Creation.Parts

  @needed [
    {"name", "part-name", "a name"},
    {"sex", "part-sex", "a sex"},
    {"people", "part-people", "a people"},
    {"class", "part-class", "a calling"},
    {"origin", "part-origin", "a past"}
  ]

  @filled %{
    "look" => "look",
    "carry" => "how they carry themselves",
    "paragraph" => "story"
  }

  @doc "The button's label: waiting for the GM's answer, writing the rest, or plain."
  @spec label(boolean(), map() | nil) :: String.t()
  def label(true, _fill), do: "Beginning after the GM's answer…"
  def label(false, %{}), do: "Writing the rest…"
  def label(false, nil), do: "Begin the tale"

  @doc """
  The parts Begin still needs, as `{section id, words}`: the ones of name,
  sex, people, calling and past that are blank (`Parts.ready?/1`).
  """
  @spec needed(map()) :: [{String.t(), String.t()}]
  def needed(parts),
    do: for({key, id, words} <- @needed, Parts.value(parts, key) == nil, do: {id, words})

  @doc "The checklist's note for the `fill` in flight and the `fill_note` of the last fill."
  @spec text(map(), map() | nil, term()) :: String.t()
  def text(_parts, %{}, _note), do: "The GM is writing the rest…"

  def text(_parts, nil, {:filled, keys}) do
    "The GM filled in the #{keys |> Enum.map(&@filled[&1]) |> words()}, marked as its " <>
      "suggestions. Change or clear any of them, then begin."
  end

  def text(_parts, nil, :failed) do
    "The GM could not fill in the blanks, so the page shows the defaults. " <>
      "Write them yourself, or begin as it is."
  end

  def text(parts, nil, _note) do
    case needed(parts) do
      [] -> "Nothing more is needed. Change what you like, or keep talking."
      _missing -> "Look, bearing and story can stay blank. The GM will write them when you begin."
    end
  end

  defp words([one]), do: one
  defp words(many), do: "#{Enum.join(Enum.drop(many, -1), ", ")} and #{List.last(many)}"
end
