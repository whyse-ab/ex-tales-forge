defmodule TalesForge.Characters.Mind.Tail do
  @moduledoc """
  Formats the dynamic mind tail (`Your mind right now` section) that sits right
  before the `This turn` section in `CharacterVoice` (#1231, #1244,
  decision 0116). Pure.
  """

  alias TalesForge.Characters.Charisma
  alias TalesForge.Characters.Mind.Roll

  @doc "The tail text for the deltas of one mind step."
  @spec format(map()) :: String.t()
  def format(%{posture: posture} = deltas) do
    [
      "## Your mind right now",
      "Mood: #{deltas.mood}",
      "Trust toward speaker: #{format_trust(deltas.trust)}",
      Charisma.cue_line(deltas[:player_cha]),
      "Posture: #{deltas.posture_id}",
      posture.maslow && "Maslow: #{posture.maslow}",
      posture.stance && "Stance: #{posture.stance}",
      concerns_line(posture.concerns),
      "Strategy: #{deltas.strategy}",
      Roll.line(Map.get(deltas, :roll)),
      "Play this strategy in your reply. Show your tells only in prose and body language; never mention numbers, labels or scores.",
      "Do not repeat the physical tell from your last reply, shown in the talk above; use another cue from ## Tells, or plain stillness when it fits better."
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n")
  end

  defp format_trust(value), do: :erlang.float_to_binary(value * 1.0, decimals: 2)

  defp concerns_line([]), do: nil

  defp concerns_line(concerns) do
    texts =
      concerns
      |> Enum.map(& &1["text"])
      |> Enum.reject(&(&1 in [nil, ""]))

    case texts do
      [] -> nil
      list -> "Concerns: " <> Enum.join(list, "; ")
    end
  end
end
