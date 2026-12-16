defmodule TalesForge.Game.Chronicle.Talk.Npc do
  @moduledoc """
  The NPC offer on top of the chronicle (`TalesForge.Game.Chronicle.Talk`,
  decision 0026). The NPC `npc` speaks to `to`. Its prompt holds its stock
  and prices. Jev reads its line and the engine checks the offer. On a
  refusal the NPC speaks again, at most 2 times in total, and corrects
  itself in character. When every line is refused, the reply has no line.

  It runs on the chronicle `rows` the turn sees and writes nothing (#930).
  `facts` are the rows the offer adds, in order; the turn books them. The
  model calls carry the session id.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts

  @tries 2

  @doc """
  The NPC `npc` speaks to `to`. Its prompt holds its stock and prices. Jev
  reads its line and the engine checks the offer. On a refusal the NPC
  speaks again, at most #{@tries} times in total, and corrects itself in
  character. When every line is refused, the reply has no line.
  It runs on the chronicle `rows` the turn sees in the session `session_id`
  and writes nothing (#930). `facts` are the rows the offer adds, in order;
  the turn books them.
  """
  @spec offer({Ecto.UUID.t(), [Chronicle.row()]}, String.t(), String.t()) :: map()
  def offer({session_id, rows} = seen, npc, to) when is_binary(session_id) and is_list(rows),
    do: line(seen, npc, {npc_prompt(rows, npc, to), @tries})

  defp line({session_id, _rows} = seen, npc, {{system, user}, _tries} = prompt) do
    case adapter().speak(system, user, session_id: session_id) do
      {:ok, spoken} -> seen |> read_line(npc, spoken) |> next({seen, npc, spoken}, prompt)
      {:error, _reason} -> %{line: nil, command: nil, outcome: :speech, facts: []}
    end
  end

  # A refused line gets one more try, with the reason. The facts of both
  # tries stay, in order.
  defp next(
         %{outcome: {:refused, reason}} = said,
         {{session_id, _rows}, npc, spoken},
         {{system, user}, tries}
       )
       when tries > 1 do
    seen = {session_id, said.rows}
    next = line(seen, npc, {{system, correction(user, spoken, reason)}, tries - 1})
    %{next | facts: said.facts ++ next.facts}
  end

  defp next(%{outcome: {:refused, _reason}} = said, _said_by, _prompt),
    do: said |> Map.put(:line, nil) |> Map.take([:line, :command, :outcome, :facts])

  defp next(said, {_seen, _npc, spoken}, _prompt),
    do: said |> Map.put(:line, spoken) |> Map.take([:line, :command, :outcome, :facts])

  # The NPC's line: Jev picks a command, and the engine decides it on
  # `rows`, giving the rows after it.
  defp read_line({session_id, rows}, npc, text) do
    case adapter().read(text, Allowed.commands(rows, npc), session_id: session_id) do
      {:ok, command} ->
        command = Commands.Say.with_words(command, text)
        {{outcome, _new}, facts} = Chronicle.decide(rows, {:resolve, npc, command})
        %{command: command, outcome: outcome, facts: facts, rows: rows ++ facts}

      :none ->
        %{command: nil, outcome: :speech, facts: [], rows: rows}
    end
  end

  defp npc_prompt(rows, npc, to) do
    wares = Enum.map_join(Facts.wares(rows, npc), "\n", &"- #{&1.item}: #{&1.copper} copper")

    system = """
    You are #{Facts.name(rows, npc)}, an innkeeper in a fantasy tale. Speak one or two \
    lines in character, in plain prose. You can offer only these goods, at these prices:
    #{if wares == "", do: "- nothing", else: wares}
    """

    {system, "#{Facts.name(rows, to)} stands at your counter."}
  end

  defp correction(user, line, reason) do
    user <>
      "\n\nYou said: \"#{line}\". That is not possible: #{reason}. " <>
      "Correct yourself in character."
  end

  defp adapter,
    do:
      Application.get_env(:ex_tales_forge, :chronicle_talk, TalesForge.Game.Chronicle.Talk.Models)
end
