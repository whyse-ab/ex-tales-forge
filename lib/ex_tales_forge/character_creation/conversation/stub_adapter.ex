defmodule TalesForge.CharacterCreation.Conversation.StubAdapter do
  @moduledoc """
  Canned creation GM turns, no model. The first player line gets one question;
  the next line is accepted. Ids come from the words the player used (the
  labels of the adventure's canon), else the first canon entry; a name comes
  from "I am Senn", "call me Senn" or "named Senn". The same input gives the
  same reply, so tests and screenshots are stable. Not a real GM: a live
  adapter replaces it in a later slice.
  """
  @behaviour TalesForge.CharacterCreation.Conversation.Adapter

  @name ~r/\b(?:[Ii] am|[Ii]'m|[Cc]all me|named|name is)\s+([A-Z][\p{L}'-]*)/u

  @impl true
  def propose(%{turns: turns, canon: canon}) do
    lines = for {:player, text} <- turns, do: text

    case lines do
      [_first] ->
        {:ok,
         %{"move" => "ask", "say" => "What name are you known by, and where did you come from?"}}

      _ ->
        {:ok, accept(canon, lines)}
    end
  end

  defp accept(canon, lines) do
    text = Enum.join(lines, " ")
    people = pick(canon.peoples, text, "human")
    class = pick(canon.classes, text, "none")
    origin = pick(canon.origins, text, nil)
    name = name(text)

    %{
      "move" => "accept",
      "say" => "Then it is written. Shall I set it down?",
      "name" => name,
      "people" => people.id,
      "class" => class.id,
      "origin" => origin.id,
      "line" => "#{people.label}, #{String.downcase(origin.label)}.",
      "paragraph" => "#{name || "A stranger"} came in from the road: #{List.last(lines)}"
    }
  end

  defp name(text) do
    case Regex.run(@name, text) do
      [_, name] -> name
      nil -> nil
    end
  end

  # The entry whose label or id the player used, else the preferred id, else the first.
  defp pick(entries, text, preferred) do
    down = String.downcase(text)

    Enum.find(entries, &mentioned?(&1, down)) ||
      Enum.find(entries, &(&1.id == preferred)) || hd(entries)
  end

  defp mentioned?(entry, down) do
    Enum.any?([entry.label, String.replace(entry.id, "_", " ")], fn word ->
      String.contains?(down, String.downcase(word))
    end)
  end
end
