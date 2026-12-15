defmodule TalesForge.Game.Ledger.Talk.Adapter do
  @moduledoc """
  The behaviour of a `TalesForge.Game.Ledger.Talk` adapter (the model
  adapter, the test stub). `read/3` is the Jev call: words in, one command
  out. `speak/3` is the LLM call: prose out. The call-type rule keeps them
  apart: the LLM gives no structured output.
  """

  @doc "Picks the command in `commands` that `text` asks for, or `:none`."
  @callback read(text :: String.t(), commands :: [String.t()], opts :: keyword()) ::
              {:ok, String.t()} | :none

  @doc "Writes prose for the `system` and `user` prompts."
  @callback speak(system :: String.t(), user :: String.t(), opts :: keyword()) ::
              {:ok, String.t()} | {:error, term()}
end

defmodule TalesForge.Game.Ledger.Talk do
  @moduledoc """
  Words on top of the fact ledger (`TalesForge.Game.Ledger`), decision 0025
  (facts first, prose after). The live game plays goods through it (#920).

  Players and NPCs use the same path: words, then Jev, then a typed command,
  then the engine. Input that starts with `/` is a slash command and goes
  straight to the engine. The commands and their grammar are the modules of
  `TalesForge.Game.Ledger.Commands`, and Jev's catalogue is generated from them
  (`Allowed.commands/3`). A known verb with a missing or unclear argument
  gives `outcome: {:clarify, reason}` in `said`: the engine books nothing and
  uses no tick, and the LLM voices the question in character from the
  player's words, the help of the verb and the missing argument (`prose`). The LLM writes prose only: the narration from the
  resolved facts and what the character perceives, and the lines of an NPC.
  No code reads items, coins or outcomes from the prose.

  An NPC prompt holds the NPC's allowed moves: the real stock and prices. Jev
  reads the NPC's line into a typed offer (`/offer <item>`) and the engine
  checks it. When the engine refuses, the NPC speaks again and corrects
  itself in character. Nothing moves.

  The adapter (`TalesForge.Game.Ledger.Talk.Adapter`) comes from
  `config :ex_tales_forge, :ledger_talk, ...` (default
  `TalesForge.Game.Ledger.Talk.Models`). The live game calls it: free text
  and slash commands from `TalesForge.Game.Sessions.submit_message/3` and the
  play page, and NPC offers from the turn when the player speaks to a seller
  (decision 0026).
  """

  alias TalesForge.Game.Ledger
  alias TalesForge.Game.Ledger.Allowed
  alias TalesForge.Game.Ledger.Commands
  alias TalesForge.Game.Ledger.Facts

  @asker "You are the narrator of a fantasy tale. The player gave a command with a missing " <>
           "or unclear part. Ask the player one short question in character about that " <>
           "part. Echo the player's words. Add no items, coins or outcomes."

  @narrator "You are the narrator of a fantasy tale. Narrate in two or three sentences, " <>
              "in the second person, what the character does and perceives. " <>
              "Use only the facts below. Add no items, coins or outcomes."

  @typedoc "What the engine resolved for one line, and the prose on top of it."
  @type said :: %{
          command: String.t() | nil,
          outcome: term(),
          facts: [Ledger.row()],
          narration: map() | nil,
          prose: String.t() | nil
        }

  @doc """
  Plays one line of player text for `actor`. Slash input goes straight to the
  engine. Other text goes to Jev, which picks a command or none (speech).
  The LLM narrates the resolved facts. `narration` is the narrator input.
  """
  @spec player(Ecto.UUID.t(), String.t(), String.t()) :: said()
  def player(session_id, actor, "/" <> _ = input),
    do: session_id |> resolve(actor, input) |> narrate()

  def player(session_id, actor, text), do: session_id |> read(actor, text) |> narrate()

  # The one path for player and NPC words: Jev picks a command, the engine checks it.
  # Two-step rule (#922): game code offers `/accept` and `/decline` to Jev
  # only while an offer to `actor` is open (`Allowed.commands/2`). Jev reads
  # "Yes." as one of them. With no open offer, "Yes." is just talk.
  defp read(session_id, actor, text) do
    rows = Ledger.load(session_id)

    case adapter().read(text, Allowed.commands(rows, actor), session_id: session_id) do
      {:ok, command} -> resolve(session_id, actor, command)
      :none -> %{session_id: session_id, actor: actor, command: nil, outcome: :speech, facts: []}
    end
  end

  defp resolve(session_id, actor, command) do
    {outcome, facts} = Ledger.run(session_id, {:resolve, actor, command})
    %{session_id: session_id, actor: actor, command: command, outcome: outcome, facts: facts}
  end

  # `/ask` is answered by the NPC in a turn (#899): the command goes back
  # unresolved, and the turn puts the hook in the NPC's context.
  defp narrate(%{outcome: {:ask, _args}} = said),
    do: said |> Map.merge(%{narration: nil, prose: nil}) |> Map.drop([:session_id, :actor])

  # A known verb with a missing or unclear argument (#937): the engine books
  # nothing, and the LLM asks the question in character.
  defp narrate(%{outcome: {:clarify, reason}, session_id: session_id} = said) do
    prose = question(reason, said.command, session_id)
    said |> Map.merge(%{narration: nil, prose: prose}) |> Map.drop([:session_id, :actor])
  end

  defp narrate(%{command: nil} = said),
    do: said |> Map.merge(%{narration: nil, prose: nil}) |> Map.drop([:session_id, :actor])

  defp narrate(%{session_id: session_id, actor: actor} = said) do
    rows = Ledger.load(session_id)

    narration = %{
      actor: Facts.name(rows, actor),
      outcome: said.outcome,
      facts: said.facts,
      perceives: Facts.perceives(rows, actor)
    }

    prose =
      case adapter().speak(@narrator, narration_text(narration), session_id: session_id) do
        {:ok, prose} -> prose
        {:error, _reason} -> nil
      end

    said |> Map.merge(%{narration: narration, prose: prose}) |> Map.drop([:session_id, :actor])
  end

  # The LLM gets the player's words, the help of the verb and the argument
  # that is missing, and echoes the words in one short question.
  defp question(reason, words, session_id) do
    case adapter().speak(@asker, question_text(reason, words), session_id: session_id) do
      {:ok, prose} -> prose
      {:error, _reason} -> "#{String.capitalize(reason.verb)} which #{reason.argument}?"
    end
  end

  defp question_text(reason, words) do
    help =
      Enum.find_value(Commands.all(), "", fn command ->
        grammar = command.grammar()
        if String.trim_leading(grammar.verb, "/") == reason.verb, do: grammar.help
      end)

    """
    The player wrote: #{words}
    The command: #{reason.verb}. #{help}
    The argument that is #{reason.problem}: #{reason.argument}
    """
  end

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

  defp outcome_text({_status, text}), do: text

  defp adapter,
    do: Application.get_env(:ex_tales_forge, :ledger_talk, TalesForge.Game.Ledger.Talk.Models)
end

defmodule TalesForge.Game.Ledger.Talk.Models do
  @moduledoc """
  The model adapter of `TalesForge.Game.Ledger.Talk`: Jev reads the words
  (`TalesForge.AI.Jev.pick/3`) and the LLM writes the prose
  (`TalesForge.AI.LLM.Prose.complete/3`).
  """

  @behaviour TalesForge.Game.Ledger.Talk.Adapter

  @question "Which game command does this text ask for? Pick none for talk that asks for " <>
              "no command."

  @impl true
  def read(text, commands, opts),
    do:
      TalesForge.AI.Jev.pick(text, commands,
        question: @question,
        purpose: "ledger_read",
        session_id: opts[:session_id]
      )

  @impl true
  def speak(system, user, opts), do: TalesForge.AI.LLM.Prose.complete(system, user, opts)
end
