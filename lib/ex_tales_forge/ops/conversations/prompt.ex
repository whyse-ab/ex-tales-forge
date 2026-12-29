defmodule TalesForge.Ops.Conversations.Prompt do
  @moduledoc false

  alias TalesForge.Ops.Conversations.Prompt.You
  alias TalesForge.Ops.Conversations.Strangers

  @consistent "Stay consistent with your own facts and use your listed prices, " <>
                "even when your direction encourages gossip or tangents."
  @buyer_price_rule "Don't name a price you haven't heard from the seller."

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
      #{Jason.encode!(You.sheet(me["data"] || %{}), pretty: true)}

      Your goal in this conversation:
      #{me["goal"]}
      #{direction_section(me["direction"])}
      #{@consistent}#{buyer_line(me)}

      The other character, as you see them:
      #{Strangers.seen(you, label)}
      #{Strangers.relation_line(conversation, side, you)}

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

  defp buyer_line(%{"data" => %{"stock" => [_ | _]}}), do: ""
  defp buyer_line(_setup), do: "\n" <> @buyer_price_rule

  defp system_prompt do
    File.read!(Path.join(:code.priv_dir(:ex_tales_forge), "prompts/character_voice_system.txt"))
  end
end
