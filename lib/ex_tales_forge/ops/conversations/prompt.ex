defmodule TalesForge.Ops.Conversations.Prompt do
  @moduledoc false

  @setup_keys ~w(name role appearance personality backstory demeanor motivations maslow concerns ocean skills stats)

  @spec build(map(), String.t()) :: [map()]
  def build(conversation, side) do
    me = conversation.setups[side]
    you = conversation.setups[other(side)]
    place = conversation.scenario["place"] || %{}

    said =
      case conversation.lines do
        [] -> "(nothing yet: you speak first)"
        lines -> Enum.map_join(lines, "\n\n", &"#{&1["name"]}: #{&1["text"]}")
      end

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
      #{seen(you)}

      The place:
      #{place["name"]}
      #{place["blurb"]}

      The conversation so far:
      #{said}

      Your turn:
      You are #{me["name"]}. Say your next line to #{you["name"]}, in your own voice, as this person. Keep your goal in mind.
      You may end the talk.
      Return ONLY valid JSON: {"narrative": "your line", "ends_talk": true when you end the talk, else false}.
      """

    [
      %{"role" => "system", "content" => system_prompt()},
      %{"role" => "user", "content" => String.trim(user)}
    ]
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

  defp seen(setup) do
    data = setup["data"]

    [setup["name"], data["role"], data["appearance"]]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.join("\n")
  end

  defp system_prompt do
    File.read!(Path.join(:code.priv_dir(:ex_tales_forge), "prompts/character_voice_system.txt"))
  end
end
