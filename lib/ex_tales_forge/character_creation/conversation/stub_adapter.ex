defmodule TalesForge.CharacterCreation.Conversation.StubAdapter do
  @moduledoc """
  Canned creation GM turns, no model. The first player line gets one question;
  the next line fills the name and the story once a name is known, else the
  stub asks for it. A name comes from "I am Senn", "call me Senn" or "named
  Senn". Like the real GM it never sets the people, class or origin. The same input gives the
  same reply, so tests and screenshots are stable. Not a real GM: a live
  adapter (`TalesForge.CharacterCreation.Conversation.LLMAdapter`) answers like
  this stub when no model is configured, and tests and screenshots use it.
  """
  @behaviour TalesForge.CharacterCreation.Conversation.Adapter

  @name ~r/\b(?:[Ii] am|[Ii]'m|[Cc]all me|named|name is)\s+([A-Z][\p{L}'-]*)/u

  @impl true
  def propose(%{turns: turns}) do
    lines = for {:player, text} <- turns, do: text
    {:ok, reply(lines)}
  end

  defp reply([_first]),
    do: ask("What name are you known by, and where did you come from?")

  defp reply(lines) do
    case name(Enum.join(lines, " ")) do
      nil -> ask("What name shall I write down for you?")
      name -> fill(lines, name)
    end
  end

  defp ask(say), do: %{"say" => say}

  defp fill(lines, name) do
    %{
      "say" => "Then it is written.",
      "name" => name,
      "paragraph" => "#{name} came in from the road: #{List.last(lines)}"
    }
  end

  defp name(text) do
    case Regex.run(@name, text) do
      [_, name] -> name
      nil -> nil
    end
  end
end
