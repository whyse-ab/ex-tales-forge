defmodule TalesForge.Ops.Conversations.Strangers do
  @moduledoc false

  alias TalesForge.Game
  alias TalesForge.World

  @quoted ~r/"[^"]*"|\x{201C}[^\x{201D}]*\x{201D}/u

  @relation_lines %{
    stranger:
      "The other character is a stranger. Follow your own rules about what you tell strangers.",
    introduced:
      "You now know the other character's name, but you only just met. Learning a name does not make them trusted.",
    known: "You know the other character."
  }

  @spec label(map(), String.t(), map()) :: String.t()
  def label(conversation, side, you) do
    if relation(conversation, side, you) == :stranger, do: stranger_label(you), else: you["name"]
  end

  @spec relation_line(map(), String.t(), map()) :: String.t()
  def relation_line(conversation, side, you),
    do: Map.fetch!(@relation_lines, relation(conversation, side, you))

  defp relation(conversation, side, you) do
    me = conversation.setups[side]

    cond do
      known_at_start?(conversation.adventure_id, me["id"], you["id"]) -> :known
      introduced?(conversation, side, you) -> :introduced
      true -> :stranger
    end
  end

  defp introduced?(conversation, side, you) do
    Enum.any?(conversation.lines, fn line ->
      line["side"] != side and Game.introduced_name?(quoted(line["text"]), you["name"])
    end)
  end

  @spec seen(map(), String.t()) :: String.t()
  def seen(you, label) do
    data = you["data"]

    parts =
      if label == you["name"],
        do: [label, data["role"], data["appearance"]],
        else: [label, data["appearance"]]

    parts
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.uniq()
    |> Enum.join("\n")
  end

  @spec line(map(), map()) :: String.t()
  def line(line, %{conversation: conversation, side: side, label: label}) do
    you = conversation.setups[other(side)]
    speaker = if line["side"] == side, do: conversation.setups[side]["name"], else: label

    text =
      if label == you["name"],
        do: line["text"],
        else: hide_names(line["text"], you["name"], label)

    "#{speaker}: #{text}"
  end

  defp other("a"), do: "b"
  defp other("b"), do: "a"

  defp known_at_start?(adventure_id, me_id, you_id) do
    pack = World.pack(adventure_id, World.new_session_features())
    player = pack.player_character["id"]
    known = List.wrap(pack.known_at_start)

    (me_id == player and you_id in known) or (you_id == player and me_id in known)
  end

  defp quoted(text), do: @quoted |> Regex.scan(text) |> Enum.map_join(" ", &hd/1)

  defp hide_names(text, name, label) do
    words = String.split(name)

    names =
      [name, List.first(words), List.last(words)]
      |> Enum.reject(&(&1 in [nil, ""]))
      |> Enum.uniq()
      |> Enum.sort_by(&(-String.length(&1)))

    @quoted
    |> Regex.split(text, include_captures: true)
    |> Enum.map_join(fn part ->
      if quoted_part?(part),
        do: part,
        else: Enum.reduce(names, part, &replace_word(&2, &1, label))
    end)
  end

  defp quoted_part?(part) do
    String.length(part) > 1 and
      ((String.starts_with?(part, "\"") and String.ends_with?(part, "\"")) or
         (String.starts_with?(part, "\u201C") and String.ends_with?(part, "\u201D")))
  end

  defp replace_word(text, name, label) do
    String.replace(text, ~r/(?<!\w)#{Regex.escape(name)}(?!\w)/iu, fn _ -> label end)
  end

  defp stranger_label(setup) do
    data = setup["data"]

    [data["cue"], data["appearance"], "a stranger"]
    |> Enum.find(&(is_binary(&1) and String.trim(&1) != ""))
  end
end
