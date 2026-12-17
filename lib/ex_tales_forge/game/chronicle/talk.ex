defmodule TalesForge.Game.Chronicle.Talk do
  @moduledoc """
  Words on top of the chronicle (`TalesForge.Game.Chronicle`), decision 0025
  (facts first, prose after). The live game plays goods through it (#920).

  Players and NPCs use the same path: words, then the free-text read
  (`TalesForge.Game.Chronicle.Talk.Read`), then a typed command, then the
  engine. Input that starts with `/` is a slash command and goes straight to
  the engine, and so does input that starts with `'` (the shortcut for
  `/say`). A short yes or no to an open offer is `/accept` or `/decline` in
  Elixir. Other text gets one Jev call with slot questions (#977): the
  verb, the person, the item and the other slot types that the offered
  verbs use. Elixir builds the command from the grammar of the verb, and a
  `/say` gets the speaker's own words, unchanged (#964). The commands and
  their grammar are the modules of `TalesForge.Game.Chronicle.Commands`,
  and Jev's menu is generated from them (`Allowed.commands/3`). A known verb with a missing or unclear argument
  gives `outcome: {:clarify, reason}` in `said`: the engine books nothing and
  uses no tick, and the LLM voices the question in character from the
  player's words, the help of the verb and the missing argument (`prose`). The LLM writes prose only: the narration from the
  resolved facts and what the character perceives, and the lines of an NPC.
  No code reads items, coins or outcomes from the prose.

  A seller's offer comes from the engine, not from an NPC line (decision
  0053): a price question in a `/say` to a seller opens the offer at the
  stock price (`TalesForge.Game.Chronicle.Commands.PriceQuestion`).

  The adapter (`TalesForge.Game.Chronicle.Talk.Adapter`) comes from
  `config :ex_tales_forge, :chronicle_talk, ...` (default
  `TalesForge.Game.Chronicle.Talk.Models`). The live game calls it: free text
  and slash commands from `TalesForge.Game.Sessions.submit_message/3` and the
  play page.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Look
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk.Question
  alias TalesForge.Game.Chronicle.Talk.Read

  @narrator "You are the narrator of a fantasy tale. Narrate in two or three sentences, " <>
              "in the second person, what the character does and perceives. " <>
              "Use only the facts below. Add no items, coins or outcomes."

  # `/look` is a casual glance (#1022, decision 0064): the narrator surveys the scene.
  @survey "You are the narrator of a fantasy tale. The character looks around. " <>
            "Survey the scene in two or three plain sentences, in the second person: " <>
            "the room, the people and what stands out. Use only what the character sees below. " <>
            "Never list items or stock, and add no coins or outcomes."

  @typedoc "What the engine resolved for one line, and the prose on top of it."
  @type said :: %{
          command: Command.t() | nil,
          outcome: term(),
          facts: [Chronicle.row()],
          narration: map() | nil,
          prose: String.t() | nil
        }

  @doc """
  Plays one line of player text for `actor`. Slash input goes straight to the
  engine. Other text goes to the free-text read, which gives a command or
  none (speech).
  The LLM narrates the resolved facts. `narration` is the narrator input.
  """
  @spec player(Ecto.UUID.t(), String.t(), String.t()) :: said()
  def player(session_id, actor, input) do
    rows = Chronicle.load(session_id)

    said =
      played(
        session_id,
        Read.pick({rows, actor}, input, reader(input, session_id)),
        {actor, input}
      )

    narrate(%{said | session_id: session_id})
  end

  defp reader(text, session_id), do: &adapter().read(text, &1, session_id: session_id)

  # The one path for player and NPC words (`Read.request/2`): Elixir or Jev
  # reads a command, the engine checks it. Two-step rule (#922): `/accept`
  # and `/decline` are offered only while an offer to `actor` is open.
  # Speech has no command and changes nothing. A clarify books nothing: the
  # `Command` holds the verb and the words as typed.
  defp played(_session_id, nil, _who),
    do: %{session_id: nil, actor: nil, command: nil, outcome: :speech, facts: []}

  defp played(session_id, {:ok, command}, _who), do: resolve(session_id, command)

  # A clarify books nothing: the `Command` holds the verb and the words as typed.
  defp played(_session_id, {:clarify, reason}, {actor, input}) do
    command = %Command{verb: Command.verb(reason.verb), actor: actor, input: input}
    %{session_id: nil, actor: nil, command: command, outcome: {:clarify, reason}, facts: []}
  end

  defp resolve(session_id, command) do
    {outcome, facts} = Chronicle.run(session_id, {:resolve, command})

    %{
      session_id: session_id,
      actor: command.actor,
      command: command,
      outcome: outcome,
      facts: facts
    }
  end

  # `/ask` is answered by the NPC in a turn (#899): the command goes back
  # unresolved. `/say` books its fact, and the listener answers in a turn
  # (#964). A known verb with a missing or unclear argument (#937): the
  # engine books nothing, and the LLM asks the question in character.
  defp narrate(%{outcome: {kind, _}} = said) when kind in [:ask, :said, :clarify],
    do: Question.finish(said, adapter())

  defp narrate(%{command: nil} = said),
    do: said |> Map.merge(%{narration: nil, prose: nil}) |> Map.drop([:session_id, :actor])

  defp narrate(%{session_id: session_id, actor: actor} = said) do
    rows = Chronicle.load(session_id)

    {prompt, perceives} = seen(said.command, rows, actor)

    narration = %{
      actor: Facts.name(rows, actor),
      outcome: said.outcome,
      facts: said.facts,
      perceives: perceives
    }

    prose =
      case adapter().speak(prompt, narration_text(narration), session_id: session_id) do
        {:ok, prose} -> prose
        {:error, _reason} -> nil
      end

    said |> Map.merge(%{narration: narration, prose: prose}) |> Map.drop([:session_id, :actor])
  end

  # A `/look` gives the narrator only the glance: appearances, no contents and no counts.
  defp seen(%Command{verb: :look}, rows, actor) do
    glance = Look.glance(rows, actor)
    {@survey, %{items: glance.things ++ glance.ground, people: glance.people}}
  end

  defp seen(_command, rows, actor), do: {@narrator, Facts.perceives(rows, actor)}

  defp narration_text(narration) do
    """
    Character: #{narration.actor}
    Engine outcome: #{outcome_text(narration.outcome)}
    New facts:
    #{Enum.map_join(narration.facts, "\n", &"- #{&1.kind}: #{Jason.encode!(&1.payload)}")}
    The character sees items: #{Enum.join(narration.perceives.items, ", ")}
    The character sees people: #{Enum.join(narration.perceives.people, ", ")}
    """
  end

  defp outcome_text({:refused, reason}), do: "refused: #{reason}"
  defp outcome_text({_status, text}), do: text

  defp adapter,
    do:
      Application.get_env(:ex_tales_forge, :chronicle_talk, TalesForge.Game.Chronicle.Talk.Models)
end
