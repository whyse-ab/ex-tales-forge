defmodule TalesForge.CharacterCreation.Conversation.PartsNote do
  @moduledoc """
  The part of the creation GM's table note (`Conversation.Prompt.note/1`) that
  says what is already set (`TalesForge.CharacterCreation.Parts`): the name,
  people, class and origin, by label, with the player's words when the player
  set them. The GM must not ask about them again or offer options for them.
  Once the people, class and origin are all set it offers no canon options at
  all, and asks for the name next when there is none. Empty while nothing is
  set.
  """

  alias TalesForge.CharacterCreation.Parts

  @kinds [{"people", :peoples}, {"class", :classes}, {"origin", :origins}]

  @doc "The sentences for the request's `parts` in its `canon` (an empty string when nothing is set)."
  @spec text(map()) :: String.t()
  def text(request) do
    parts = Map.get(request, :parts, %{})
    canon = Map.get(request, :canon)

    case set(parts, canon) do
      [] -> ""
      set -> "Already set: #{Enum.join(set, "; ")}. Do not ask about these again. " <> next(parts)
    end
  end

  defp set(parts, canon) do
    name =
      if n = Parts.value(parts, "name"), do: ["name #{n}#{words(parts["name"], n)}"], else: []

    name ++
      for {kind, list} <- @kinds, part = parts[kind], part != nil do
        label = label(Map.fetch!(canon, list), part.value)
        "#{kind} #{part.value} (#{label}#{words(part, label)})"
      end
  end

  defp label(entries, id), do: Enum.find_value(entries, id, &(&1.id == id && &1.label))

  defp words(%{set_by: :player, words: words}, shown) when is_binary(words) do
    if String.downcase(words) == String.downcase(shown),
      do: "",
      else: ", the player's words \"#{words}\""
  end

  defp words(_part, _shown), do: ""

  defp next(parts) do
    cond do
      not Parts.core?(parts) ->
        "Offer options only for what is not set. "

      Parts.value(parts, "name") ->
        "People, class and origin are all set: offer no options for them. "

      true ->
        "People, class and origin are all set: offer no options for them, and ask for the name next. "
    end
  end
end
