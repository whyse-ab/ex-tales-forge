defmodule TalesForgeWeb.CreationFoot.Note do
  @moduledoc """
  The words around "Begin the tale": the button's label in the dock
  (`TalesForgeWeb.CreationFoot`), and what the checklist at the end of the
  page says (`TalesForgeWeb.CreationChecklist`). The checklist names the
  parts still needed for Begin, or that nothing more is needed.
  """
  alias TalesForge.Characters.Creation.Parts

  @needed [
    {"name", "part-name", "a name"},
    {"sex", "part-sex", "a sex"},
    {"people", "part-people", "a people"},
    {"class", "part-class", "a calling"},
    {"origin", "part-origin", "a past"}
  ]

  @doc "The button's label: waiting for the GM's answer, or plain."
  @spec label(boolean()) :: String.t()
  def label(true), do: "Beginning after the GM's answer…"
  def label(false), do: "Begin the tale"

  @doc """
  The parts Begin still needs, as `{section id, words}`: the ones of name,
  sex, people, calling and past that are blank (`Parts.ready?/1`).
  """
  @spec needed(map()) :: [{String.t(), String.t()}]
  def needed(parts),
    do: for({key, id, words} <- @needed, Parts.value(parts, key) == nil, do: {id, words})

  @doc "The checklist's note: that the text parts can stay blank, or that nothing more is needed."
  @spec text(map()) :: String.t()
  def text(parts) do
    case needed(parts) do
      [] ->
        "Nothing more is needed. Change what you like, or keep talking."

      _missing ->
        "Look, bearing and story are optional; leave them blank and we'll fill in plain details when you begin."
    end
  end
end
