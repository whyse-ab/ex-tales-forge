defmodule TalesForge.Game.Chronicle.Talk.Question do
  @moduledoc """
  The clarifying question of a slash command with a missing or unclear
  argument (#937). The LLM voices it in character. It is given the words of
  the player, the help of the verb and the missing argument, and it echoes
  the words. The engine books nothing (`TalesForge.Game.Chronicle.Talk`).
  """

  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Prose

  @asker "You are the narrator of a fantasy tale. The player gave a command with a missing " <>
           "or unclear part. Ask the player one short question in character about that " <>
           "part. Echo the player's words. Add no items, coins or outcomes."

  @doc """
  The `said` of an `/ask`, a `/say` or a clarify outcome. An ask and a say
  have no prose (the turn answers them). A clarify has the question as its
  prose, written by the
  `adapter` (`TalesForge.Game.Chronicle.Talk.Adapter`); a plain question stands
  in when the LLM fails.
  """
  @spec finish(map(), module()) :: map()
  def finish(%{session_id: session_id} = said, adapter) do
    prose = said.outcome |> clarify() |> voiced(adapter, {said.command.input, session_id})

    said |> Map.merge(%{narration: nil, prose: prose}) |> Map.drop([:session_id, :actor])
  end

  defp clarify({:clarify, reason}), do: reason
  defp clarify(_turn_answers), do: nil

  defp voiced(nil, _adapter, _said), do: nil
  defp voiced(%{question: question}, _adapter, _said), do: question
  defp voiced(reason, adapter, said), do: ask(adapter, reason, said)

  defp ask(adapter, reason, {words, session_id}) do
    case adapter.speak(@asker, text(reason, words), session_id: session_id) do
      {:ok, prose} -> Prose.plain(prose)
      {:error, _reason} -> "#{String.capitalize(reason.verb)} which #{reason.argument}?"
    end
  end

  defp options(%{options: [_ | _] = names}),
    do: "The people here who have it: #{Enum.join(names, ", ")}\n"

  defp options(_reason), do: ""

  defp text(reason, words) do
    help =
      Enum.find_value(Commands.all(), "", fn command ->
        grammar = command.grammar()
        if String.trim_leading(grammar.verb, "/") == reason.verb, do: grammar.help
      end)

    """
    The player wrote: #{words}
    The command: #{reason.verb}. #{help}
    The argument that is #{reason.problem}: #{reason.argument}
    """ <> options(reason)
  end
end
