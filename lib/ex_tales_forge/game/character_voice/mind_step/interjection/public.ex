defmodule TalesForge.Game.CharacterVoice.MindStep.Interjection.Public do
  @moduledoc """
  Which witnesses may step in (#1311): only when the player makes the
  exchange public, and first the witnesses the words name or address.
  """

  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Commands.Epithet
  alias TalesForge.Game.Chronicle.Commands.Named
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session

  @whisper ~r/\bwhisper\w*\b/i
  @loud ~r/\b(shout\w*|yell\w*|scream\w*|everyone|everybody|all of you|you all)\b/i

  @spec witnesses(map(), [String.t()]) :: [String.t()]
  def witnesses(%{session: game} = turn, present) do
    rows = turn.chronicle ++ turn.facts
    words = words(rows, Cast.player(game.id))

    if Regex.match?(@whisper, words) do
      []
    else
      choose(Enum.map(present, &{&1, Session.id(game.id, &1) || &1}), rows, {words, turn})
    end
  end

  defp words(rows, player) do
    said =
      rows
      |> Facts.facts("said")
      |> Enum.filter(&(&1["speaker"] == player))
      |> List.last(%{})

    said["words"] || ""
  end

  defp choose(witnesses, rows, {words, turn}) do
    named = for {slug, id} <- witnesses, named?(rows, id, words), do: slug

    cond do
      named != [] -> named
      Regex.match?(@loud, words) or threat_or_attack?(turn) -> Enum.map(witnesses, &elem(&1, 0))
      true -> []
    end
  end

  defp threat_or_attack?(%{intent: %PlayerAction{action: %SingleAction{} = action}}) do
    action.action_type == :combat or Map.get(action.parameters || %{}, "skill") == "intimidation"
  end

  defp threat_or_attack?(_turn), do: false

  defp named?(rows, id, words),
    do: Named.of(rows, [id], words) == id or Epithet.addressed(rows, [id], words) == id
end
