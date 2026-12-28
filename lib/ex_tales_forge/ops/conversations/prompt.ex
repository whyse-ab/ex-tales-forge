defmodule TalesForge.Ops.Conversations.Prompt do
  @moduledoc false

  alias TalesForge.Ops.Conversations.Strangers

  @setup_keys ~w(name role appearance personality backstory demeanor motivations maslow concerns ocean skills stats)

  @spec build(map(), String.t()) :: [map()]
  def build(conversation, side) do
    me = conversation.setups[side]
    you = conversation.setups[other(side)]
    place = conversation.scenario["place"] || %{}
    label = Strangers.label(conversation, side, you)

    user =
      """
      The scenario:
      #{conversation.scenario["text"]}

      You:
      #{Jason.encode!(Map.take(me["data"], @setup_keys), pretty: true)}

      Your goal in this conversation:
      #{me["goal"]}
      #{direction_section(me["direction"])}
      The other character, as you see them:
      #{Strangers.seen(you, label)}

      The place:
      #{place["name"]}
      #{place["blurb"]}

      The conversation so far:
      #{said(conversation, side, label)}

      Your turn:
      You are #{me["name"]}. Say your next line to #{label}, in your own voice, as this person. Keep your goal in mind.
      You may end the talk.
      Return ONLY valid JSON: {"narrative": "your line", "ends_talk": true when you end the talk, else false}.
      """

    [
      %{"role" => "system", "content" => system_prompt()},
      %{"role" => "user", "content" => String.trim(user)}
    ]
  end

  defp said(%{lines: []}, _side, _label), do: "(nothing yet: you speak first)"

  defp said(conversation, side, label) do
    Enum.map_join(
      conversation.lines,
      "\n\n",
      &Strangers.line(&1, %{conversation: conversation, side: side, label: label})
    )
  end

  defp other("a"), do: "b"
  defp other("b"), do: "a"

  defp direction_section(text) when is_binary(text) do
    case String.trim(text) do
      "" -> ""
      trimmed -> "\nDirection for how you speak and act:\n#{trimmed}\n"
    end
  end

  defp direction_section(_), do: ""

  defp system_prompt do
    File.read!(Path.join(:code.priv_dir(:ex_tales_forge), "prompts/character_voice_system.txt"))
  end
end
