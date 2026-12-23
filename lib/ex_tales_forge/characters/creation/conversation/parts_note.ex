defmodule TalesForge.Characters.Creation.Conversation.PartsNote do
  @moduledoc """
  The part of the creation GM's table note (`Conversation.Prompt.note/1`) that
  says what is already set (`TalesForge.Characters.Creation.Parts`): the name,
  people, class and origin, by label, with the player's words when the player
  set them (on one line, so they cannot add a line to the note). The GM must
  not ask about them again, and it does not offer lists of choices. Once the
  people, class and origin are all set it asks for the name next when there is
  none. Empty while nothing is set. Then the values the player declined
  (`TalesForge.Characters.Creation.Declined`), quoted, so the GM never sends
  them again.
  """

  alias TalesForge.Characters.Creation.Conversation.PageText
  alias TalesForge.Characters.Creation.{Declined, Parts}

  @kinds [{"people", :peoples}, {"class", :classes}, {"origin", :origins}]

  @doc "The sentences for the request's `parts` in its `canon` (an empty string when nothing is set)."
  @spec text(map()) :: String.t()
  def text(request) do
    parts = Map.get(request, :parts, %{})
    canon = Map.get(request, :canon)

    case set(parts, canon) do
      [] -> ""
      set -> "Already set: #{Enum.join(set, "; ")}. Do not ask about these again. " <> next(parts)
    end <> Declined.text(Map.get(request, :declined))
  end

  defp set(parts, canon) do
    name =
      if n = Parts.value(parts, "name"),
        do: ["name #{PageText.safe(n)}#{words(parts["name"], n)}"],
        else: []

    name ++
      for {kind, list} <- @kinds, part = parts[kind], part != nil do
        label = label(Map.fetch!(canon, list), part.value)
        "#{kind} #{part.value} (#{label}#{words(part, label)})"
      end
  end

  defp label(entries, id), do: Enum.find_value(entries, id, &(&1.id == id && &1.label))

  defp words(%{set_by: :player, words: words}, shown) when is_binary(words) do
    words = PageText.safe(words)

    if String.downcase(words) == String.downcase(shown),
      do: "",
      else: ", the player's words \"#{words}\""
  end

  defp words(_part, _shown), do: ""

  defp next(parts) do
    cond do
      not Parts.core?(parts) ->
        "Ask only about what is not set, and offer no list of choices. "

      Parts.value(parts, "name") ->
        "People, class and origin are all set. "

      true ->
        "People, class and origin are all set: ask for the name next. "
    end
  end
end
